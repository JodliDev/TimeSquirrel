import { Inject, Injectable, OnModuleInit } from "@nestjs/common";
import { Cron, CronExpression } from "@nestjs/schedule";
import { Kysely, Transaction } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { ServerResponse } from "../ServerResponse";
import { regenerateTimeblockIcs } from "../caldav/timeblock-ics";
import { generateTaskIcs, TaskPayload } from "../caldav/task-ics";
import { canCreateTeam, canEdit, inScope, UserScope, visibleTo } from "../auth/scope";
import { SessionService, storedToken } from "./session.service";
import { SyncNotifier } from "./sync-notifier.service";

export interface DeletionEntry {
	syncIdHash: string;
	table: string;
	deleteDate: number;
}
export interface DeletionResponseEntry {
	syncIdHash: string;
	tableName: string;
	deleteDate: number;
	teamId: number | null;
}

export interface SyncPayload {
	syncIdHash: string;
	lastChange: number;
	isTeam?: boolean;
	userId?: number;
	[key: string]: any;
}

interface SyncResponse extends ServerResponse {
	data: {
		updates: Record<string, string[]>;
		deletions: DeletionResponseEntry[];
		/** The client sends this as cursor with its next sync */
		cursor?: number;
		/** Whether the client should sync again right away to receive more changes */
		hasMore?: boolean;
		/** See Session.purchaseIdVersion. The client loads the purchase ids again if it changed */
		purchaseIdVersion?: number;
	}
}
export interface SyncChanges {
	updates?: SyncUpdates;
	deletions?: SyncDeletions;
}

export type SyncUpdates = Record<string, SyncPayload[]>;
export type SyncDeletions = DeletionEntry[];

/**
 * Thrown if a change is sent for an entry that the user is not allowed to change, delete (see {@link canEdit})
 * or create in the team (see {@link canCreateTeam}).
 * Working clients never send such changes (but the permissions of a user could have changed while offline).
 * All changes of the sync (or CalDav request) are rolled back.
 */
export class SyncPermissionError extends Error {
	private readonly tableName: string;
	private readonly replacePayload: string | null;
	private readonly deletePayload: DeletionResponseEntry | null;
	
	constructor(tableName: string, replacePayload: string | null, deletePayload: DeletionResponseEntry | null) {
		super("No permission for this entry");
		this.tableName = tableName;
		this.replacePayload = replacePayload;
		this.deletePayload = deletePayload;
	}
	
	/** The changes the client needs to undo the refused change, in the format of a sync response */
	syncResponse(): SyncResponse {
		return {
			success: false,
			message: "errorNoEntryPermission",
			data: {
				updates: this.replacePayload ? groupPayloads([{ tableName: this.tableName, payload: this.replacePayload }]) : {},
				deletions: this.deletePayload ? [this.deletePayload] : [],
			}
		};
	}
}
/** Creates the {@link SyncPermissionError} for the existing entry [syncId], which the client should restore */
async function buildSyncPermissionError(db: Transaction<KyselyDatabase>, syncId: number, syncIdHash: string, tableName: string) {
	const entry = await db
		.selectFrom("SyncEntry")
		.select(["payload"])
		.where("syncId", "=", syncId)
		.executeTakeFirstOrThrow();
	return new SyncPermissionError(tableName, entry.payload, null);
}

/** Deletions are kept for this many months, so devices that have not synced for a while still receive them. */
export const DELETION_RETENTION_MONTHS = 3;

/** Maximum number of entries and deletions (together) of a sync response */
export const MAX_DOWNLOAD_ENTRIES = 100;

export const TIMEBLOCK_TABLE = "timeblocks";
export const PROJECT_TABLE = "projects";
export const TASK_TABLE = "tasks";
export const RECORDINGS_TABLE = "recordings";
export const SYNC_TABLES = [PROJECT_TABLE, TIMEBLOCK_TABLE, RECORDINGS_TABLE, TASK_TABLE];

export function createPayloadMap(): {[key: string]: string[]} {
	return {
		[PROJECT_TABLE]: [],
		[TIMEBLOCK_TABLE]: [],
		[RECORDINGS_TABLE]: [],
		[TASK_TABLE]: [],
	};
}

/** Groups the payloads of [entries] by table (the format of the updates of a sync response) */
export function groupPayloads(entries: { tableName: string; payload: string }[]): {[key: string]: string[]} {
	const updatesPayload = createPayloadMap();
	for (const entry of entries) {
		const tableName = entry.tableName;
		if (updatesPayload[tableName]) {
			updatesPayload[tableName].push(entry.payload);
		} else {
			updatesPayload[tableName] = [entry.payload];
		}
	}
	return updatesPayload;
}


/**
 * A running write transaction of {@link SyncService.writeTransaction}. Remembers whose entries it changed, so their
 * devices can be notified once it is committed (see {@link SyncNotifier}).
 */
export class SyncWrite {
	readonly trx: Transaction<KyselyDatabase>;
	/** Users whose personal entries were changed */
	readonly changedUsers = new Set<number>();
	/** Teams whose entries were changed */
	readonly changedTeams = new Set<number>();
	
	constructor(trx: Transaction<KyselyDatabase>) {
		this.trx = trx;
	}
	
	/** Remembers a change of a personal entry of [userId], or of an entry of the team [teamId] */
	markChanged(userId: number, teamId: number | null): void {
		if(teamId === null) {
			this.changedUsers.add(userId);
		} else {
			this.changedTeams.add(teamId);
		}
	}
}

@Injectable()
export class SyncService implements OnModuleInit {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	@Inject(SessionService)
	private readonly sessionService: SessionService;
	
	@Inject(SyncNotifier)
	private readonly syncNotifier: SyncNotifier;
	
	/** Last syncOrderId that was given to a changed SyncEntry or Deletion (see {@link nextSyncOrderId}) */
	private lastSyncOrderId = 0;
	/** Resolves once the last write transaction is finished (see {@link writeTransaction}) */
	private lastWrite: Promise<unknown> = Promise.resolve();
	
	constructor(db: Kysely<KyselyDatabase>, sessionService: SessionService, syncNotifier: SyncNotifier) {
		this.db = db;
		this.sessionService = sessionService;
		this.syncNotifier = syncNotifier;
	}
	
	async onModuleInit(): Promise<void> {
		const entries = await this.db.selectFrom("SyncEntry").select((eb) => eb.fn.max("syncOrderId").as("max")).executeTakeFirst();
		const deletions = await this.db.selectFrom("Deletion").select((eb) => eb.fn.max("syncOrderId").as("max")).executeTakeFirst();
		this.lastSyncOrderId = Math.max(entries?.max ?? 0, deletions?.max ?? 0);
	}
	
	/**
	 * Every change of a SyncEntry or Deletion gets the next syncOrderId, so clients only need to remember the highest
	 * syncOrderId they received. Only valid inside {@link writeTransaction}.
	 * The change belongs to the personal entries of [userId] or to the team [teamId] (see {@link SyncWrite.markChanged}).
	 */
	private nextSyncOrderId(write: SyncWrite, userId: number, teamId: number | null): number {
		write.markChanged(userId, teamId);
		return ++this.lastSyncOrderId;
	}
	
	/**
	 * Runs [callback] in a transaction after all previous write transactions are finished.
	 * syncOrderIds are therefore committed in the order they were given out, so a client can never receive a syncOrderId
	 * while a smaller one is not committed yet.
	 * Every transaction that writes SyncEntries or Deletions has to use this.
	 * After the transaction is committed, the devices that receive its changes are notified (see {@link SyncNotifier}).
	 */
	writeTransaction<T>(callback: (write: SyncWrite) => Promise<T>): Promise<T> {
		const result = this.lastWrite.then(async () => {
			const { value, write } = await this.db.transaction().execute(async (trx) => {
				const write = new SyncWrite(trx);
				return { value: await callback(write), write };
			});
			this.syncNotifier.notifyChanges(write.changedUsers, write.changedTeams, this.lastSyncOrderId);
			return value;
		});
		this.lastWrite = result.catch(() => undefined);
		return result;
	}

	/**
	 * Returns up to {@link MAX_DOWNLOAD_ENTRIES} entries and deletions that [scope] receives (see {@link visibleTo})
	 * and that were changed after [cursor] (the cursor of the previous response, everything if undefined).
	 * Then writes [updates] and [deletions]. If [scope] is not allowed to do one of the changes, nothing is written and
	 * the stored entry (or a deletion for refused team entries that do not exist yet) is returned
	 * (in the format of a sync response) with the message `errorNoEntryPermission`.
	 */
	async sync(scope: UserScope, token: string, cursor?: number, updates?: SyncUpdates, deletions?: SyncDeletions, purchaseIdVersion?: number): Promise<SyncResponse> {
		try {
			return await this.syncInTransaction(scope, token, cursor ?? 0, updates, deletions, purchaseIdVersion);
		}
		catch(e) {
			if(e instanceof SyncPermissionError) {
				// Has the format of a sync response, so the client can undo its change like a normal sync
				return e.syncResponse();
			}
			throw e;
		}
	}
	
	private async syncInTransaction(scope: UserScope, token: string, cursor: number, updates?: SyncUpdates, deletions?: SyncDeletions, purchaseIdVersion?: number): Promise<SyncResponse> {
		return await this.writeTransaction(async (write) => {
			const trx = write.trx;
			// One more than needed, to know if there are more changes
			let loadedUpdates = await trx
				.selectFrom("SyncEntry")
				.select(["payload", "tableName", "syncOrderId"])
				.where(visibleTo(scope))
				.where("syncOrderId", ">", cursor)
				.orderBy("syncOrderId")
				.limit(MAX_DOWNLOAD_ENTRIES + 1)
				.execute();
			
			const hasMore = loadedUpdates.length > MAX_DOWNLOAD_ENTRIES;
			loadedUpdates = loadedUpdates.slice(0, MAX_DOWNLOAD_ENTRIES);
			const lastUpdatesSyncId = loadedUpdates.length ? loadedUpdates[loadedUpdates.length - 1].syncOrderId : 0;
			
			
			let loadedDeletionsSql = trx
				.selectFrom("Deletion")
				.select(["syncIdHash", "tableName", "deleteDate", "teamId", "syncOrderId"])
				.where(visibleTo(scope))
				.where("syncOrderId", ">", cursor);
			if(hasMore) {
				loadedDeletionsSql = loadedDeletionsSql.where("syncOrderId", "<", lastUpdatesSyncId);
			}
			const loadedDeletions = await loadedDeletionsSql
				.orderBy("syncOrderId")
				.execute();
			
			const now = await this.writeChanges(write, scope, { updates, deletions });
			await this.renewSession(trx, scope.userId, token!, now);
			
			return {
				success: true,
				data: {
					updates: groupPayloads(loadedUpdates),
					deletions: loadedDeletions,
					// If everything was sent, the client does not need the changes it just sent
					cursor: hasMore
						? Math.max(
							lastUpdatesSyncId,
							loadedDeletions.length ? loadedDeletions[loadedDeletions.length - 1].syncOrderId : 0,
						)
						: this.lastSyncOrderId,
					hasMore,
					teamId: scope.teamId,
					permissions: scope.permissions,
					purchaseIdVersion,
				},
			};
		});
	}

	private async renewSession(trx: Transaction<KyselyDatabase>, userId: number, token: string, now: number): Promise<void> {
		await trx
			.updateTable("Session")
			.set({
				lastSync: now,
				expires: this.sessionService.getNewExpiry(),
			})
			.where("userId", "=", userId)
			.where("token", "=", storedToken(token, false))
			.where("isCalDav", "=", false)
			.execute();
	}
	
	/**
	 * Writes the changes returned by [collectChanges] (in the same format as sent by the client) in one transaction
	 * and regenerates the ics of all affected timeblocks and tasks.
	 * syncDate has to be set inside the transaction, so a CalDav sync token (Date.now()) can never be newer than
	 * the syncDate of entries that are not yet written to the database
	 * @returns The syncDate of the written changes
	 */
	async writeChanges(
		write: SyncWrite,
		scope: UserScope,
		changes: SyncChanges,
	): Promise<number> {
		const now = Date.now();
		const changedTimeblocks = new Set<string>();
		await this.processDeletions(write, scope, changes.deletions, now, changedTimeblocks);
		await this.processUpdates(write, scope, changes.updates, now, changedTimeblocks);
		await regenerateTimeblockIcs(write.trx, scope, changedTimeblocks, now);
		return now;
	}

	/**
	 * Deletes the share links of the personal entry [syncIdHash] of [userId] in [tableName] (see ShareService), when it is
	 * deleted or moved into the team. For a project, the links of its tasks are deleted as well.
	 */
	private async deleteShares(db: Transaction<KyselyDatabase>, userId: number, tableName: string, syncIdHash: string): Promise<void> {
		if(tableName === PROJECT_TABLE) {
			await db
				.deleteFrom("Shares")
				.where("userId", "=", userId)
				.where("projectIdHash", "=", syncIdHash)
				.execute();
		}
		else if(tableName === TASK_TABLE) {
			await db
				.deleteFrom("Shares")
				.where("userId", "=", userId)
				.where("shareType", "=", "task")
				.where("entryIdHash", "=", syncIdHash)
				.execute();
		}
	}

	/**
	 * Adds the syncIdHash of the main timeblock (the timeblock itself, or the one it overrides) to [changedTimeblocks],
	 * so its ics can be regenerated.
	 */
	private addChangedTimeblock(changedTimeblocks: Set<string>, tableName: string, syncIdHash: string, overrideFor?: string | null): void {
		if(tableName === TIMEBLOCK_TABLE) {
			changedTimeblocks.add(overrideFor || syncIdHash);
		}
	}

	/**
	 * Deletes the entries of [deletions] (and the entries of deleted projects) and stores the deletions for other devices.
	 * Throws a {@link SyncPermissionError} for entries that [scope] is not allowed to edit (see {@link canEdit}).
	 */
	private async processDeletions(
		write: SyncWrite,
		scope: UserScope,
		deletions: DeletionEntry[] | undefined,
		now: number,
		changedTimeblocks: Set<string>
	): Promise<void> {
		const db = write.trx;
		if (!deletions || !Array.isArray(deletions)) {
			return;
		}

		for (const entry of deletions) {
			if (!entry?.syncIdHash || !entry?.table) {
				continue;
			}

			const existingEntry = await db
				.selectFrom("SyncEntry")
				.select(["syncId", "userId", "teamId", "tableName", "projectIdHash", "overrideFor"])
				.where(inScope(scope))
				.where("tableName", "=", entry.table)
				.where("syncIdHash", "=", entry.syncIdHash)
				.executeTakeFirst();
			if(existingEntry && !canEdit(scope, existingEntry)) {
				throw await buildSyncPermissionError(db, existingEntry.syncId, entry.syncIdHash, entry.table);
			}
			const teamId = existingEntry?.teamId ?? null;

			if(existingEntry) {
				await db
					.deleteFrom("SyncEntry")
					.where("syncId", "=", existingEntry.syncId)
					.execute();
			}
			
			if(teamId === null) {
				// Only personal entries can be shared (see ShareService)
				await this.deleteShares(db, scope.userId, entry.table, entry.syncIdHash);
			}

			if(entry.table == PROJECT_TABLE) {
				await db
					.deleteFrom("SyncEntry")
					.where(inScope(scope))
					.where("projectIdHash", "=", entry.syncIdHash)
					.execute();
			}

			this.addChangedTimeblock(changedTimeblocks, entry.table, entry.syncIdHash, existingEntry?.overrideFor);

			const existingDeletion = await db
				.selectFrom("Deletion")
				.select("deletionId")
				.where(inScope(scope))
				.where("tableName", "=", entry.table)
				.where("syncIdHash", "=", entry.syncIdHash)
				.executeTakeFirst();

			if (!existingDeletion) {
				await db
					.insertInto("Deletion")
					.values({
						userId: scope.userId,
						teamId: teamId ?? null,
						tableName: entry.table,
						syncIdHash: entry.syncIdHash,
						deleteDate: entry.deleteDate,
						syncDate: now,
						syncOrderId: this.nextSyncOrderId(write, scope.userId, teamId),
						projectIdHash: existingEntry?.projectIdHash ?? null,
					})
					.execute();
			}
		}
	}

	/**
	 * Creates or updates the entries of [updates]. Existing entries are only overwritten by newer changes.
	 * lastChange is limited to the current time, so a faulty client cannot make an entry unchangeable for other devices.
	 * Throws a {@link SyncPermissionError} if [scope] is not allowed to edit the existing entry (see {@link canEdit})
	 * or to create a team entry (or move an entry into the team, see {@link canCreateTeam}).
	 * Entries marked with isTeam are skipped if [scope] is not part of a team.
	 * The userId of the creator is added to every payload.
	 */
	private async processUpdates(
		write: SyncWrite,
		scope: UserScope,
		updates: Record<string, SyncPayload[]> | undefined,
		now: number,
		changedTimeblocks: Set<string>
	): Promise<void> {
		const db = write.trx;
		if (!updates || typeof updates !== "object") {
			return;
		}

		for (const tableName in updates) {
			const payloadList = updates[tableName];
			if (!Array.isArray(payloadList)) {
				continue;
			}

			for (const item of payloadList) {
				if (!item?.syncIdHash || typeof item.syncIdHash !== "string" || (item.isTeam && scope.teamId == null)) {
					continue;
				}

				const itemLastChange = Math.min(item.lastChange ?? 0, now);
				item.lastChange = itemLastChange;
				const projectIdHash = typeof item.projectId === "string" ? item.projectId : null;
				const overrideFor = typeof item.overrideFor === "string" ? item.overrideFor : null;
				// Timeblocks depend on other entries, so their ics is regenerated after all updates are written
				const ics = tableName === TASK_TABLE ? generateTaskIcs(item as TaskPayload) : undefined;
				
				const existingEntry = await db
					.selectFrom("SyncEntry")
					.select(["syncId", "userId", "teamId", "lastChange", "overrideFor", "projectIdHash", "tableName", "syncIdHash"])
					.where(inScope(scope))
					.where("syncIdHash", "=", item.syncIdHash)
					.where("tableName", "=", tableName)
					.executeTakeFirst();
				
				if(!existingEntry || existingEntry.userId != null || !item.userId) {
					// We do not want to override the userId if the original user does not exist any more
					item.userId = existingEntry?.userId ?? scope.userId;
				}
				
				if(item.isTeam == undefined) {
					item.isTeam = existingEntry?.teamId != null;
				}
				const payloadJson = JSON.stringify(item);
				
				// - Members could hide specific entries in a team project from other team members. As long as it is their own entry
				// - Admins and members with canWrite can even do that for all entries.
				// It would be weird but would not create harm. And keeping it open like that makes it possible to move
				// your own entries that were accidentally saved in the wrong project.
				if(existingEntry) {
					if(existingEntry.lastChange < itemLastChange) {
						// Only admins and members with canWrite can change entries that are not theirs.
						// Only checked for changes that would be written: Clients send entries again if they were
						// interrupted before they saved that the server accepted them
						if(!canEdit(scope, existingEntry)) {
							throw await buildSyncPermissionError(db, existingEntry.syncId, existingEntry.syncIdHash, tableName);
						}
						if(!item.isTeam && existingEntry.teamId != null) {
							// When entries are moved out from a team project to a personal project, others would never find out about them.
							// To prevent the original user from deleting their own entry as well,
							// the client needs to ignore team deletions for entries that exist outside the team.
							await db
								.insertInto("Deletion")
								.values({
									userId: scope.userId,
									teamId: existingEntry.teamId,
									tableName: existingEntry.tableName,
									syncIdHash: existingEntry.syncIdHash,
									deleteDate: item.lastChange,
									syncDate: now,
									syncOrderId: this.nextSyncOrderId(write, scope.userId, existingEntry.teamId),
									projectIdHash: existingEntry?.projectIdHash ?? null,
								})
								.execute();
						}
						else if(item.isTeam && existingEntry.teamId == null) {
							if(!canCreateTeam(scope, tableName)) {
								throw await buildSyncPermissionError(db, existingEntry.syncId, existingEntry.syncIdHash, tableName);
							}
							// Only personal entries can be shared (see ShareService)
							await this.deleteShares(db, scope.userId, tableName, existingEntry.syncIdHash);
							// The entry is moved (back) into the team. A team deletion from moving it out before
							// (by any member) must not delete it on devices that receive both
							await db
								.deleteFrom("Deletion")
								.where("teamId", "=", scope.teamId)
								.where("syncIdHash", "=", existingEntry.syncIdHash)
								.execute();
						}
						
						await db
							.updateTable("SyncEntry")
							.set({
								tableName,
								teamId: item.isTeam ? scope.teamId : null,
								syncDate: now,
								syncOrderId: this.nextSyncOrderId(write, scope.userId, item.isTeam ? scope.teamId : null),
								lastChange: itemLastChange,
								payload: payloadJson,
								projectIdHash,
								overrideFor,
								ics,
							})
							.where("syncId", "=", existingEntry.syncId)
							.execute();
						if(tableName === TASK_TABLE && !item.isTeam && existingEntry.projectIdHash !== projectIdHash) {
							// The links of a task follow it into its new project (see deleteShares)
							await db
								.updateTable("Shares")
								.set({ projectIdHash: projectIdHash ?? "" })
								.where("userId", "=", scope.userId)
								.where("shareType", "=", "task")
								.where("entryIdHash", "=", item.syncIdHash)
								.execute();
						}
						// The previous main timeblock also needs to be regenerated if overrideFor has changed
						this.addChangedTimeblock(changedTimeblocks, tableName, item.syncIdHash, existingEntry.overrideFor);
						this.addChangedTimeblock(changedTimeblocks, tableName, item.syncIdHash, overrideFor);
					}
				} else {
					const teamId = item.isTeam ? scope.teamId : null;
					if(teamId !== null && !canCreateTeam(scope, tableName)) {
						throw new SyncPermissionError(tableName, null, {
							syncIdHash: item.syncIdHash,
							tableName: tableName,
							deleteDate: 0,
							teamId: teamId
						});
					}
					await db
						.insertInto("SyncEntry")
						.values({
							syncIdHash: item.syncIdHash,
							userId: scope.userId,
							teamId,
							tableName,
							syncDate: now,
							syncOrderId: this.nextSyncOrderId(write, scope.userId, teamId),
							lastChange: itemLastChange,
							payload: payloadJson,
							projectIdHash,
							overrideFor,
							ics,
						})
						.execute();
					// An entry can be created again with the syncIdHash of a deleted entry (e.g. when a CalDav client moves
					// an event to another calendar), so devices must not delete it after receiving it.
					// Only deletions of the scope of the new entry are removed: Team members still need a team deletion
					// if the entry is re-created as a personal entry (e.g. a CalDav client moving an event into a personal calendar).
					await db
						.deleteFrom("Deletion")
						.where(teamId === null
							? (eb) => eb.and([eb("userId", "=", scope.userId), eb("teamId", "is", null)])
							: (eb) => eb("teamId", "=", teamId))
						.where("syncIdHash", "=", item.syncIdHash)
						.execute();
					this.addChangedTimeblock(changedTimeblocks, tableName, item.syncIdHash, overrideFor);
				}
			}
		}
	}

	/** Removes all deletions that were synced to the server more than {@link DELETION_RETENTION_MONTHS} months ago. */
	@Cron(CronExpression.EVERY_DAY_AT_MIDNIGHT)
	async deleteOldDeletions(): Promise<void> {
		const threshold = new Date();
		threshold.setMonth(threshold.getMonth() - DELETION_RETENTION_MONTHS);

		await this.db
			.deleteFrom("Deletion")
			.where("syncDate", "<", threshold.getTime())
			.execute();
	}
}
