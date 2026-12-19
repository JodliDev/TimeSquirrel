import { Inject, Injectable } from "@nestjs/common";
import { Kysely, Selectable, Transaction } from "kysely";
import { randomBytes } from "crypto";
import { KyselyDatabase } from "../database/definitions";
import { ServerResponse } from "../ServerResponse";
import { Share, SHARE_TYPES, ShareType } from "../database/tables/Share";
import { UserScope } from "../auth/scope";
import { DeletionEntry, PROJECT_TABLE, SyncPayload, SyncService, TASK_TABLE } from "./sync.service";

/** Number of random bytes of a share token */
const TOKEN_BYTES = 32;
/** Maximum number of changed and deleted tasks of one {@link ShareService.change} */
export const MAX_SHARE_CHANGES = 100;

const SHARE_NOT_FOUND: ServerResponse = { success: false, message: "shareNotFound" };
const PROJECT_NOT_FOUND: ServerResponse = { success: false, message: "projectNotFound" };
const TASK_NOT_FOUND: ServerResponse = { success: false, message: "taskNotFound" };
const INVALID_SHARE: ServerResponse = { success: false, message: "invalidShare" };
const INVALID_TASK: ServerResponse = { success: false, message: "invalidTask" };

/** The table of the entries that are shared by each type of share */
const SHARED_TABLES: Record<ShareType, string> = {
	project: PROJECT_TABLE,
	task: TASK_TABLE,
};

interface ShareResponse {
	shareId: number;
	shareType: ShareType;
	entryIdHash: string;
	projectIdHash: string;
	token: string;
	canCreate: boolean;
	canEdit: boolean;
	canDelete: boolean;
	createdDate: number;
	expires: number | null;
}

interface SharePermissions {
	canCreate?: boolean;
	canEdit?: boolean;
	canDelete?: boolean;
}

/** A share link as read by the ShareGuard */
export type ShareRow = Pick<Selectable<Share>, "shareId" | "userId" | "shareType" | "entryIdHash" | "canCreate" | "canEdit" | "canDelete" | "expires">;

/** Thrown inside the write transaction of {@link ShareService.change} to roll it back and respond with [response] */
class ShareChangeError extends Error {
	readonly response: ServerResponse;

	constructor(response: ServerResponse) {
		super(response.message);
		this.response = response;
	}
}

function toShareResponse(row: Selectable<Share>): ShareResponse {
	// noinspection PointlessBooleanExpressionJS
	return {
		shareId: row.shareId,
		shareType: row.shareType,
		entryIdHash: row.entryIdHash,
		projectIdHash: row.projectIdHash,
		token: row.token,
		canCreate: !!row.canCreate,
		canEdit: !!row.canEdit,
		canDelete: !!row.canDelete,
		createdDate: row.createdDate,
		expires: row.expires,
	};
}

function isShareType(value: unknown): value is ShareType {
	return SHARE_TYPES.includes(value as ShareType);
}

/**
 * Reads the permissions of [body]. Values that are not booleans are left out.
 * A share of a single task can neither create tasks nor delete its task, so canCreate and canDelete are always false.
 */
function parsePermissions(body: Record<string, unknown>, shareType: ShareType): SharePermissions {
	const permissions: SharePermissions = {};
	for(const key of ["canCreate", "canEdit", "canDelete"] as const) {
		if(typeof body[key] === "boolean") {
			permissions[key] = body[key];
		}
	}
	if(shareType === "task") {
		permissions.canCreate = false;
		permissions.canDelete = false;
	}
	return permissions;
}

/** Returns the expiry date of [value]: null for null, undefined if missing, or false if it is invalid */
function parseExpires(value: unknown): number | null | undefined | false {
	if(value === undefined || value === null) {
		return value;
	}
	return typeof value === "number" && Number.isSafeInteger(value) && value > 0 ? value : false;
}


/**
 * Share links of personal entries. Anyone who holds the token of a link can load the tasks it gives access to
 * ({@link load}) and change them with the permissions of the link ({@link change}). There is no live sync for holders of
 * a link. What a link gives access to depends on its type:
 * - `project`: all tasks of a personal project. Tasks can be created in it (with canCreate)
 * - `task`: only a single personal task (in whichever project it currently is). It can not be moved to another
 *   project, and it can never be deleted through the link
 *
 * The tasks stay personal entries of the owner: Changes are written in the scope of the owner, so the owner's devices
 * are notified and receive them with the normal sync (and their ics is regenerated for CalDav).
 * Shares are deleted together with their entry, or when it is moved into the team (see SyncService).
 */
@Injectable()
export class ShareService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	@Inject(SyncService)
	private readonly syncService: SyncService;

	constructor(db: Kysely<KyselyDatabase>, syncService: SyncService) {
		this.db = db;
		this.syncService = syncService;
	}

	/** The personal entry [syncIdHash] of [userId] in [tableName], or undefined if it does not exist on the server */
	private async findOwnEntry(userId: number, tableName: string, syncIdHash: string) {
		return await this.db
			.selectFrom("SyncEntry")
			.select("projectIdHash")
			.where("userId", "=", userId)
			.where("teamId", "is", null)
			.where("tableName", "=", tableName)
			.where("syncIdHash", "=", syncIdHash)
			.executeTakeFirst();
	}

	/** All shares of type [shareType] of the entry [entryIdHash] of [scope] (including expired ones) */
	async list(scope: UserScope, shareType: unknown, entryIdHash: unknown): Promise<ServerResponse> {
		if(!isShareType(shareType) || typeof entryIdHash !== "string") {
			return INVALID_SHARE;
		}
		const shares = await this.db
			.selectFrom("Shares")
			.selectAll()
			.where("userId", "=", scope.userId)
			.where("shareType", "=", shareType)
			.where("entryIdHash", "=", entryIdHash)
			.orderBy("createdDate")
			.execute();
		return { success: true, data: { shares: shares.map(toShareResponse) } };
	}

	/**
	 * Creates a share link of type `shareType` for the personal entry `entryIdHash` of [scope], with the permissions of
	 * [body] (missing ones are false) and the optional expiry date `expires` (milliseconds since epoch).
	 */
	async create(scope: UserScope, body: Record<string, unknown>): Promise<ServerResponse> {
		const shareType = body.shareType;
		const entryIdHash = body.entryIdHash;
		const expires = parseExpires(body.expires);
		if(!isShareType(shareType) || typeof entryIdHash !== "string" || expires === false) {
			return INVALID_SHARE;
		}
		const entry = await this.findOwnEntry(scope.userId, SHARED_TABLES[shareType], entryIdHash);
		if(!entry) {
			return shareType === "task" ? TASK_NOT_FOUND : PROJECT_NOT_FOUND;
		}
		const permissions = parsePermissions(body, shareType);
		const share = await this.db
			.insertInto("Shares")
			.values({
				userId: scope.userId,
				shareType,
				entryIdHash,
				projectIdHash: shareType === "task" ? entry.projectIdHash ?? "" : entryIdHash,
				token: randomBytes(TOKEN_BYTES).toString("base64url"),
				canCreate: permissions.canCreate ?? false,
				canEdit: permissions.canEdit ?? false,
				canDelete: permissions.canDelete ?? false,
				createdDate: Date.now(),
				expires: expires ?? null,
			})
			.returningAll()
			.executeTakeFirstOrThrow();
		return { success: true, data: { share: toShareResponse(share) } };
	}

	/** Changes the permissions and the expiry date (null removes it) of a share of [scope]. Missing values are kept */
	async update(scope: UserScope, shareId: unknown, body: Record<string, unknown>): Promise<ServerResponse> {
		const expires = parseExpires(body.expires);
		if(typeof shareId !== "number" || expires === false) {
			return INVALID_SHARE;
		}
		const existing = await this.db
			.selectFrom("Shares")
			.select("shareType")
			.where("shareId", "=", shareId)
			.where("userId", "=", scope.userId)
			.executeTakeFirst();
		if(!existing) {
			return SHARE_NOT_FOUND;
		}
		const share = await this.db
			.updateTable("Shares")
			.set({ ...parsePermissions(body, existing.shareType), ...(expires === undefined ? {} : { expires }) })
			.where("shareId", "=", shareId)
			.where("userId", "=", scope.userId)
			.returningAll()
			.executeTakeFirst();
		return share ? { success: true, data: { share: toShareResponse(share) } } : SHARE_NOT_FOUND;
	}

	/** Deletes a share of [scope], so its link stops working */
	async delete(scope: UserScope, shareId: unknown): Promise<ServerResponse> {
		if(typeof shareId !== "number") {
			return INVALID_SHARE;
		}
		const result = await this.db
			.deleteFrom("Shares")
			.where("shareId", "=", shareId)
			.where("userId", "=", scope.userId)
			.executeTakeFirst();
		return result.numDeletedRows > 0n ? { success: true } : SHARE_NOT_FOUND;
	}

	/** The share of [token] (expired or not), or undefined if it does not exist (see ShareGuard) */
	async findShare(token: string): Promise<ShareRow | undefined> {
		const share = await this.db
			.selectFrom("Shares")
			.select(["shareId", "userId", "shareType", "entryIdHash", "canCreate", "canEdit", "canDelete", "expires"])
			.where("token", "=", token)
			.executeTakeFirst();
		// noinspection PointlessBooleanExpressionJS
		return share && { ...share, canCreate: !!share.canCreate, canEdit: !!share.canEdit, canDelete: !!share.canDelete };
	}

	/** The stored personal task [syncIdHash] of the owner of [share] (in any project) */
	private async findTask(db: Kysely<KyselyDatabase> | Transaction<KyselyDatabase>, share: ShareRow, syncIdHash: string) {
		return await db
			.selectFrom("SyncEntry")
			.select(["payload", "projectIdHash", "lastChange"])
			.where("userId", "=", share.userId)
			.where("teamId", "is", null)
			.where("tableName", "=", TASK_TABLE)
			.where("syncIdHash", "=", syncIdHash)
			.executeTakeFirst();
	}

	/**
	 * The type, the permissions and the tasks of [share]. Shares of projects also contain the project, shares of tasks
	 * only the task (as long as it is a personal task of the owner).
	 */
	async load(share: ShareRow): Promise<ServerResponse> {
		const isTask = share.shareType === "task";
		const permissions = { canCreate: !isTask && share.canCreate, canEdit: share.canEdit, canDelete: !isTask && share.canDelete };
		if(isTask) {
			const task = await this.findTask(this.db, share, share.entryIdHash);
			if(!task) {
				return SHARE_NOT_FOUND;
			}
			return {
				success: true,
				data: { shareType: share.shareType, permissions, tasks: [{ payload: task.payload }] },
			};
		}

		const project = await this.db
			.selectFrom("SyncEntry")
			.select("payload")
			.where("userId", "=", share.userId)
			.where("teamId", "is", null)
			.where("tableName", "=", PROJECT_TABLE)
			.where("syncIdHash", "=", share.entryIdHash)
			.executeTakeFirst();
		if(!project) {
			return SHARE_NOT_FOUND;
		}
		const tasks = await this.db
			.selectFrom("SyncEntry")
			.select("payload")
			.where("userId", "=", share.userId)
			.where("teamId", "is", null)
			.where("tableName", "=", TASK_TABLE)
			.where("projectIdHash", "=", share.entryIdHash)
			.orderBy("syncId")
			.execute();
		return {
			success: true,
			data: { shareType: share.shareType, project: project.payload, permissions, tasks },
		};
	}

	/**
	 * Applies changes of the holder of the link [share] to the tasks it gives access to:
	 * - [updates]: Full payloads of tasks (as sent by the sync). With a share of a project, tasks that do not exist yet
	 *   are created, and all tasks are written into the project of the link. With a share of a task, only that task can
	 *   be changed, and it stays in its project.
	 * - [deletions]: Objects with the syncIdHash of tasks to delete. Tasks the link does not give access to are ignored.
	 *   A share of a task can not delete anything.
	 *
	 * The changes are written like a sync of the owner (see SyncService.writeChanges).
	 * If one of the changes is not allowed by the permissions of the link, nothing is written and the message is
	 * `errorNoEntryPermission` (the client loads the shared tasks again).
	 */
	async change(share: ShareRow, updates: unknown, deletions: unknown): Promise<ServerResponse> {
		const updateList = updates ?? [];
		const deletionList = deletions ?? [];
		if(!Array.isArray(updateList) || !Array.isArray(deletionList) || updateList.length + deletionList.length > MAX_SHARE_CHANGES) {
			return INVALID_TASK;
		}

		try {
			return await this.syncService.writeTransaction(async (write) => {
				const trx = write.trx;
				const refuse = (): never => {
					throw new ShareChangeError({
						success: false,
						message: "errorNoEntryPermission",
					});
				};
				/** Whether the link gives access to the stored task [syncIdHash] */
				const isShared = (syncIdHash: string, task: { projectIdHash: string | null }): boolean =>
					share.shareType === "task" ? syncIdHash === share.entryIdHash : task.projectIdHash === share.entryIdHash;

				const now = Date.now();
				const payloads: SyncPayload[] = [];
				for(const item of updateList) {
					const syncIdHash = item["syncIdHash"].toString() as string;
					const existing = await this.findTask(trx, share, syncIdHash);
					if(existing) {
						// Other tasks of the owner can not be reached through the link
						if(!isShared(syncIdHash, existing) || !share.canEdit) {
							refuse();
						}
					} else if(share.shareType === "task" || !share.canCreate) {
						refuse();
					}
					// Tasks can not be moved out of their project, or created in other projects
					const projectId = share.shareType === "task" ? existing?.projectIdHash : share.entryIdHash;
					payloads.push({ ...item, projectId });
				}

				// The task of a share of a task can never be deleted through it
				if(deletionList.length && (share.shareType === "task" || !share.canDelete)) {
					refuse();
				}

				const deletionEntries: DeletionEntry[] = [];
				for(const item of deletionList) {
					const syncIdHash = item["syncIdHash"].toString() as string;
					const existing = await this.findTask(trx, share, syncIdHash);
					// Only tasks of the link can be deleted
					if(!existing || !isShared(syncIdHash, existing)) {
						continue;
					}
					deletionEntries.push({ syncIdHash, table: TASK_TABLE, deleteDate: now });
				}

				const ownerScope: UserScope = { userId: share.userId, teamId: null, permissions: null };
				await this.syncService.writeChanges(write, ownerScope, {
					updates: { [TASK_TABLE]: payloads },
					deletions: deletionEntries,
				});
				return { success: true };
			});
		}
		catch(e) {
			if(e instanceof ShareChangeError) {
				return e.response;
			}
			throw e;
		}
	}
}
