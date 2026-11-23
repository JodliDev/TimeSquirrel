import { Inject, Injectable } from "@nestjs/common";
import { Cron, CronExpression } from "@nestjs/schedule";
import { Kysely, Transaction } from "kysely";
import { KyselyDatabase } from "./database/definitions";
import { ServerResponse } from "./ServerResponse";
import { storedToken, UserService } from "./user.service";
import { regenerateTimeblockIcs } from "./caldav/timeblock-ics";
import { generateTaskIcs, TaskPayload } from "./caldav/task-ics";

export interface DeletionEntry {
	syncIdHash: string;
	table: string;
	deleteDate: number;
}

export interface SyncPayload {
	syncIdHash: string;
	lastChange: number;
	[key: string]: any;
}

export interface SyncChanges {
	updates?: Record<string, SyncPayload[]>;
	deletions?: DeletionEntry[];
}

export interface SyncRequest {
	userId?: number;
	token?: string;
	lastSync?: number;
	updates?: Record<string, SyncPayload[]>;
	deletions?: DeletionEntry[];
}

/** Deletions are kept for this many months, so devices that have not synced for a while still receive them. */
export const DELETION_RETENTION_MONTHS = 3;

export const TIMEBLOCK_TABLE = "timeblocks";
export const PROJECT_TABLE = "projects";
export const TASK_TABLE = "tasks";
export const RECORDINGS_TABLE = "recordings";

export function createPayloadMap(): {[key: string]: string[]} {
	return {
		[PROJECT_TABLE]: [],
		[TIMEBLOCK_TABLE]: [],
		[RECORDINGS_TABLE]: [],
		[TASK_TABLE]: [],
	};
}


@Injectable()
export class SyncService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	@Inject(UserService)
	private readonly userService: UserService;
	
	constructor(db: Kysely<KyselyDatabase>, userService: UserService) {
		this.db = db;
		this.userService = userService;
	}

	async sync(body: SyncRequest): Promise<ServerResponse> {
		const { userId, token, lastSync, updates, deletions } = body;
		
		if(!userId || !(await this.userService.checkSession(userId, token))) {
			return {
				success: false,
				message: "errorNoPermission",
			};
		}
		
		return await this.db.transaction().execute(async (trx) => {
			const loadedDeletions = await trx
				.selectFrom("Deletion")
				.selectAll()
				.where("userId", "=", userId)
				.where("syncDate", ">", lastSync ?? 0)
				.execute();
			
			const loadedUpdates = await trx
				.selectFrom("SyncEntry")
				.select(["payload", "tableName"])
				.where("userId", "=", userId)
				.where("syncDate", ">", lastSync ?? 0)
				.orderBy("syncId")
				.execute();
			
			const now = await this.writeChanges(trx, userId, { updates, deletions });
			await this.renewSession(trx, userId, token!, now);
			
			const updatesPayload = createPayloadMap();
			for (const entry of loadedUpdates) {
				const tableName = entry.tableName;
				if (updatesPayload[tableName]) {
					updatesPayload[tableName].push(entry.payload);
				} else {
					updatesPayload[tableName] = [entry.payload];
				}
			}
			
			return {
				success: true,
				data: {
					updates: updatesPayload,
					deletions: loadedDeletions,
				},
			};
		});
	}

	private async renewSession(trx: Transaction<KyselyDatabase>, userId: number, token: string, now: number): Promise<void> {
		await trx
			.updateTable("Session")
			.set({
				lastSync: now,
				expires: this.userService.getNewExpiry(),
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
		db: Transaction<KyselyDatabase>,
		userId: number,
		changes: SyncChanges,
	): Promise<number> {
		const now = Date.now();
		const changedTimeblocks = new Set<string>();
		await this.processDeletions(db, userId, changes.deletions, now, changedTimeblocks);
		await this.processUpdates(db, userId, changes.updates, now, changedTimeblocks);
		await regenerateTimeblockIcs(db, userId, changedTimeblocks, now);
		return now;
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

	private async processDeletions(
		db: Transaction<KyselyDatabase>,
		userId: number,
		deletions: DeletionEntry[] | undefined,
		now: number,
		changedTimeblocks: Set<string>
	): Promise<void> {
		if (!deletions || !Array.isArray(deletions)) {
			return;
		}

		for (const entry of deletions) {
			if (!entry?.syncIdHash || !entry?.table) {
				continue;
			}

			const existingEntry = await db
				.selectFrom("SyncEntry")
				.select(["projectIdHash", "overrideFor"])
				.where("userId", "=", userId)
				.where("tableName", "=", entry.table)
				.where("syncIdHash", "=", entry.syncIdHash)
				.executeTakeFirst();

			await db
				.deleteFrom("SyncEntry")
				.where("userId", "=", userId)
				.where("tableName", "=", entry.table)
				.where("syncIdHash", "=", entry.syncIdHash)
				.execute();
			
			if(entry.table == PROJECT_TABLE) {
				await db
					.deleteFrom("SyncEntry")
					.where("userId", "=", userId)
					.where("projectIdHash", "=", entry.syncIdHash)
					.execute();
			}

			this.addChangedTimeblock(changedTimeblocks, entry.table, entry.syncIdHash, existingEntry?.overrideFor);

			const existingDeletion = await db
				.selectFrom("Deletion")
				.select("deletionId")
				.where("userId", "=", userId)
				.where("tableName", "=", entry.table)
				.where("syncIdHash", "=", entry.syncIdHash)
				.executeTakeFirst();

			if (!existingDeletion) {
				await db
					.insertInto("Deletion")
					.values({
						userId,
						tableName: entry.table,
						syncIdHash: entry.syncIdHash,
						deleteDate: entry.deleteDate,
						syncDate: now,
						projectIdHash: existingEntry?.projectIdHash ?? null,
					})
					.execute();
			}
		}
	}

	private async processUpdates(
		db: Transaction<KyselyDatabase>,
		userId: number,
		updates: Record<string, SyncPayload[]> | undefined,
		now: number,
		changedTimeblocks: Set<string>
	): Promise<void> {
		if (!updates || typeof updates !== "object") {
			return;
		}

		for (const tableName in updates) {
			const payloadList = updates[tableName];
			if (!Array.isArray(payloadList)) {
				continue;
			}

			for (const item of payloadList) {
				if (!item?.syncIdHash || typeof item.syncIdHash !== "string") {
					continue;
				}

				const itemLastChange = item?.lastChange ?? 0;
				const payloadJson = JSON.stringify(item);
				const projectIdHash = typeof item.projectId === "string" ? item.projectId : null;
				const overrideFor = typeof item.overrideFor === "string" ? item.overrideFor : null;
				// Timeblocks depend on other entries, so their ics is regenerated after all updates are written
				const ics = tableName === TASK_TABLE ? generateTaskIcs(item as TaskPayload) : undefined;

				const existingEntry = await db
					.selectFrom("SyncEntry")
					.selectAll()
					.where("userId", "=", userId)
					.where("syncIdHash", "=", item.syncIdHash)
					.executeTakeFirst();

				if (existingEntry) {
					if (existingEntry.lastChange < itemLastChange) {
						await db
							.updateTable("SyncEntry")
							.set({
								userId,
								tableName,
								syncDate: now,
								lastChange: itemLastChange,
								payload: payloadJson,
								projectIdHash,
								overrideFor,
								ics,
							})
							.where("userId", "=", userId)
							.where("syncIdHash", "=", item.syncIdHash)
							.execute();
						// The previous main timeblock also needs to be regenerated if overrideFor has changed
						this.addChangedTimeblock(changedTimeblocks, tableName, item.syncIdHash, existingEntry.overrideFor);
						this.addChangedTimeblock(changedTimeblocks, tableName, item.syncIdHash, overrideFor);
					}
				} else {
					await db
						.insertInto("SyncEntry")
						.values({
							syncIdHash: item.syncIdHash,
							userId,
							tableName,
							syncDate: now,
							lastChange: itemLastChange,
							payload: payloadJson,
							projectIdHash,
							overrideFor,
							ics,
						})
						.execute();
					// An entry can be created again with the syncIdHash of a deleted entry (e.g. when a CalDav client moves
					// an event to another calendar), so devices must not delete it after receiving it
					await db
						.deleteFrom("Deletion")
						.where("userId", "=", userId)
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
