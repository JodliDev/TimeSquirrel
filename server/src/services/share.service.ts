import { Inject, Injectable } from "@nestjs/common";
import { Kysely, Selectable, Transaction } from "kysely";
import { randomBytes } from "crypto";
import { KyselyDatabase } from "../database/definitions";
import { ServerResponse } from "../ServerResponse";
import { ProjectShare } from "../database/tables/ProjectShare";
import { UserScope } from "../auth/scope";
import { DeletionEntry, PROJECT_TABLE, SyncPayload, SyncService, TASK_TABLE } from "./sync.service";

/** Number of random bytes of a share token */
const TOKEN_BYTES = 32;
/** Maximum number of changed and deleted tasks of one {@link ShareService.change} */
export const MAX_SHARE_CHANGES = 100;

const SHARE_NOT_FOUND: ServerResponse = { success: false, message: "shareNotFound" };
const PROJECT_NOT_FOUND: ServerResponse = { success: false, message: "projectNotFound" };
const INVALID_SHARE: ServerResponse = { success: false, message: "invalidShare" };
const INVALID_TASK: ServerResponse = { success: false, message: "invalidTask" };

interface ShareResponse {
	projectShareId: number;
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
export type ShareRow = Pick<Selectable<ProjectShare>, "projectShareId" | "userId" | "projectIdHash" | "canCreate" | "canEdit" | "canDelete" | "expires">;

/** Thrown inside the write transaction of {@link ShareService.change} to roll it back and respond with [response] */
class ShareChangeError extends Error {
	readonly response: ServerResponse;

	constructor(response: ServerResponse) {
		super(response.message);
		this.response = response;
	}
}

function toShareResponse(row: Selectable<ProjectShare>): ShareResponse {
	// noinspection PointlessBooleanExpressionJS
	return {
		projectShareId: row.projectShareId,
		projectIdHash: row.projectIdHash,
		token: row.token,
		canCreate: !!row.canCreate,
		canEdit: !!row.canEdit,
		canDelete: !!row.canDelete,
		createdDate: row.createdDate,
		expires: row.expires,
	};
}

/** Reads the permissions of [body]. Values that are not booleans are left out */
function parsePermissions(body: Record<string, unknown>): SharePermissions {
	const permissions: SharePermissions = {};
	for(const key of ["canCreate", "canEdit", "canDelete"] as const) {
		if(typeof body[key] === "boolean") {
			permissions[key] = body[key];
		}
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
 * Share links of personal projects. Anyone who holds the token of a link can load the tasks of its project ({@link load})
 * and change them with the permissions of the link ({@link change}). There is no live sync for holders of a link.
 *
 * The tasks stay personal entries of the owner: Changes are written in the scope of the owner, so the owner's devices
 * are notified and receive them with the normal sync (and their ics is regenerated for CalDav).
 * Shares are deleted together with their project, or when the project is moved into the team (see SyncService).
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

	/** Whether [projectIdHash] is a personal project of [userId] that exists on the server */
	private async isOwnProject(userId: number, projectIdHash: string): Promise<boolean> {
		const project = await this.db
			.selectFrom("SyncEntry")
			.select("syncId")
			.where("userId", "=", userId)
			.where("teamId", "is", null)
			.where("tableName", "=", PROJECT_TABLE)
			.where("syncIdHash", "=", projectIdHash)
			.executeTakeFirst();
		return !!project;
	}

	/** All shares of the project [projectIdHash] of [scope] (including expired ones) */
	async list(scope: UserScope, projectIdHash: string): Promise<ServerResponse> {
		const shares = await this.db
			.selectFrom("ProjectShares")
			.selectAll()
			.where("userId", "=", scope.userId)
			.where("projectIdHash", "=", projectIdHash)
			.orderBy("createdDate")
			.execute();
		return { success: true, data: { shares: shares.map(toShareResponse) } };
	}

	/**
	 * Creates a share link for the personal project [projectIdHash] of [scope], with the permissions of [body] (missing ones
	 * are false) and the optional expiry date `expires` (milliseconds since epoch).
	 */
	async create(scope: UserScope, projectIdHash: string, body: Record<string, unknown>): Promise<ServerResponse> {
		const expires = parseExpires(body.expires);
		if(expires === false) {
			return INVALID_SHARE;
		}
		if(!await this.isOwnProject(scope.userId, projectIdHash)) {
			return PROJECT_NOT_FOUND;
		}
		const permissions = parsePermissions(body);
		const share = await this.db
			.insertInto("ProjectShares")
			.values({
				userId: scope.userId,
				projectIdHash: projectIdHash as string,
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
	async update(scope: UserScope, projectShareId: unknown, body: Record<string, unknown>): Promise<ServerResponse> {
		const expires = parseExpires(body.expires);
		if(typeof projectShareId !== "number" || expires === false) {
			return INVALID_SHARE;
		}
		const share = await this.db
			.updateTable("ProjectShares")
			.set({ ...parsePermissions(body), ...(expires === undefined ? {} : { expires }) })
			.where("projectShareId", "=", projectShareId)
			.where("userId", "=", scope.userId)
			.returningAll()
			.executeTakeFirst();
		return share ? { success: true, data: { share: toShareResponse(share) } } : SHARE_NOT_FOUND;
	}

	/** Deletes a share of [scope], so its link stops working */
	async delete(scope: UserScope, projectShareId: unknown): Promise<ServerResponse> {
		if(typeof projectShareId !== "number") {
			return INVALID_SHARE;
		}
		const result = await this.db
			.deleteFrom("ProjectShares")
			.where("projectShareId", "=", projectShareId)
			.where("userId", "=", scope.userId)
			.executeTakeFirst();
		return result.numDeletedRows > 0n ? { success: true } : SHARE_NOT_FOUND;
	}

	/** The share of [token] (expired or not), or undefined if it does not exist (see ShareGuard) */
	async findShare(token: string): Promise<ShareRow | undefined> {
		const share = await this.db
			.selectFrom("ProjectShares")
			.select(["projectShareId", "userId", "projectIdHash", "canCreate", "canEdit", "canDelete", "expires"])
			.where("token", "=", token)
			.executeTakeFirst();
		// noinspection PointlessBooleanExpressionJS
		return share && { ...share, canCreate: !!share.canCreate, canEdit: !!share.canEdit, canDelete: !!share.canDelete };
	}

	/** The stored task [syncIdHash] of the owner of [share] (in any project) */
	private async findTask(trx: Transaction<KyselyDatabase>, share: ShareRow, syncIdHash: string) {
		return await trx
			.selectFrom("SyncEntry")
			.select(["payload", "projectIdHash", "lastChange"])
			.where("userId", "=", share.userId)
			.where("teamId", "is", null)
			.where("tableName", "=", TASK_TABLE)
			.where("syncIdHash", "=", syncIdHash)
			.executeTakeFirst();
	}

	/** The project, the permissions and all tasks of [share] */
	async load(share: ShareRow): Promise<ServerResponse> {
		const project = await this.db
			.selectFrom("SyncEntry")
			.select("payload")
			.where("userId", "=", share.userId)
			.where("teamId", "is", null)
			.where("tableName", "=", PROJECT_TABLE)
			.where("syncIdHash", "=", share.projectIdHash)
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
			.where("projectIdHash", "=", share.projectIdHash)
			.orderBy("syncId")
			.execute();
		return {
			success: true,
			data: {
				project: project.payload,
				permissions: { canCreate: share.canCreate, canEdit: share.canEdit, canDelete: share.canDelete },
				tasks: tasks,
			},
		};
	}

	/**
	 * Applies changes of the holder of the link [share] to the tasks of its project:
	 * - [updates]: Full payloads of tasks (as sent by the sync). Tasks that do not exist yet are created.
	 *   They are always written into the project of the link.
	 * - [deletions]: Objects with the syncIdHash of tasks to delete. Tasks of other projects are ignored.
	 *
	 * The changes are written like a sync of the owner (see SyncService.writeChanges).
	 * If one of the changes is not allowed by the permissions of the link, nothing is written and the message is
	 * `errorNoEntryPermission` (the client loads the project again).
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

				const now = Date.now();
				const payloads: SyncPayload[] = [];
				for(const item of updateList) {
					const syncIdHash = item["syncIdHash"].toString() as string;
					const existing = await this.findTask(trx, share, syncIdHash);
					if(existing) {
						// Tasks of other projects of the owner can not be reached through the link
						if(existing.projectIdHash !== share.projectIdHash || !share.canEdit) {
							refuse();
						}
					} else if(!share.canCreate) {
						refuse();
					}
					// Tasks can not be moved out of the project, or created in other projects
					payloads.push({ ...item, projectId: share.projectIdHash });
				}
				
				if(deletionList.length && !share.canDelete) {
					refuse();
				}
				
				const deletionEntries: DeletionEntry[] = [];
				for(const item of deletionList) {
					const syncIdHash = item["syncIdHash"].toString() as string;
					const existing = await this.findTask(trx, share, syncIdHash);
					// Only tasks of the project can be deleted
					if(!existing || existing.projectIdHash !== share.projectIdHash) {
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
