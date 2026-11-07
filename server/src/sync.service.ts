import { Inject, Injectable, Logger } from "@nestjs/common";
import { Cron, CronExpression } from "@nestjs/schedule";
import { Kysely } from "kysely";
import { KyselyDatabase } from "./database/definitions";
import { TIMEBLOCKS_TABLE, TimeblockPayload } from "./caldav/timeblock";
import { buildTimeblockEvent } from "./caldav/timeblock-ical";
import { ServerResponse } from "./ServerResponse";
import { UserService } from "./user.service";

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

export interface SyncRequest {
	userId?: number;
	token?: string;
	lastSync?: number;
	updates?: Record<string, SyncPayload[]>;
	deletions?: DeletionEntry[];
}

/** Deletions are kept for this many months, so devices that have not synced for a while still receive them. */
export const DELETION_RETENTION_MONTHS = 3;

export function createPayloadMap(): {[key: string]: string[]} {
	return {
		projects: [],
		timeblocks: [],
		recordings: [],
		tasks: [],
	};
}

@Injectable()
export class SyncService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	@Inject(UserService)
	private readonly userService: UserService;

	private readonly logger = new Logger(SyncService.name);
	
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

		// The transaction makes sure that no CalDAV request reads in between.
		// [now] is taken inside, so all changes have a syncDate newer than any CalDAV sync token that was created before (see CalDavServer)
		return this.db.transaction().execute(trx => this.syncInTransaction(trx, userId, token!, lastSync, updates, deletions));
	}

	private async syncInTransaction(
		db: Kysely<KyselyDatabase>,
		userId: number,
		token: string,
		lastSync: number | undefined,
		updates: Record<string, SyncPayload[]> | undefined,
		deletions: DeletionEntry[] | undefined,
	): Promise<ServerResponse> {
		const now = Date.now();

		const loadedDeletions = await db
			.selectFrom("Deletion")
			.selectAll()
			.where("userId", "=", userId)
			.where("syncDate", ">", lastSync ?? 0)
			.execute();

		const loadedUpdates = await db
			.selectFrom("SyncEntry")
			.select(["payload", "tableName"])
			.where("userId", "=", userId)
			.where("syncDate", ">", lastSync ?? 0)
			.orderBy("syncId")
			.execute();
		
		await this.processDeletions(db, userId, deletions, now);
		await this.processUpdates(db, userId, updates, now);

		await db
			.updateTable("Session")
			.set({
				lastSync: now,
				expires: this.userService.getNewExpiry(),
			})
			.where("userId", "=", userId)
			.where("token", "=", token)
			.execute();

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
	}

	private async processDeletions(
		db: Kysely<KyselyDatabase>,
		userId: number,
		deletions: DeletionEntry[] | undefined,
		now: number
	): Promise<void> {
		if (!deletions || !Array.isArray(deletions)) {
			return;
		}

		for (const entry of deletions) {
			if (!entry?.syncIdHash || !entry?.table) {
				continue;
			}

			const deletedEntry = await db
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

			// Overrides are part of the CalDAV resource of their recurring timeblock, so that resource changes as well
			if(deletedEntry?.overrideFor) {
				await db
					.updateTable("SyncEntry")
					.set({ syncDate: now })
					.where("userId", "=", userId)
					.where("tableName", "=", TIMEBLOCKS_TABLE)
					.where("syncIdHash", "=", deletedEntry.overrideFor)
					.execute();
			}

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
						projectIdHash: deletedEntry?.projectIdHash ?? null,
					})
					.execute();
			}
		}
	}

	private async processUpdates(
		db: Kysely<KyselyDatabase>,
		userId: number,
		updates: Record<string, SyncPayload[]> | undefined,
		now: number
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
				const calDavColumns = tableName === TIMEBLOCKS_TABLE ? this.getCalDavColumns(item as TimeblockPayload) : {};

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
								...calDavColumns,
							})
							.where("userId", "=", userId)
							.where("syncIdHash", "=", item.syncIdHash)
							.execute();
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
							...calDavColumns,
						})
						.execute();
				}
			}
		}
	}

	/**
	 * Returns the values of the CalDAV columns of the SyncEntry of [timeblock] (its VEVENT, project and the timeblock it overrides)
	 */
	private getCalDavColumns(timeblock: TimeblockPayload): { ics: string | null; projectIdHash: string | null; overrideFor: string | null } {
		let ics: string | null = null;
		try {
			ics = buildTimeblockEvent(timeblock);
		}
		catch(error) {
			// The VEVENT is built again when it is loaded. That will fail as well and the timeblock will be skipped
			this.logger.warn(`Could not build the VEVENT of timeblock ${timeblock.syncIdHash}: ${error}`);
		}
		return {
			ics,
			projectIdHash: timeblock.projectId ? String(timeblock.projectId) : null,
			overrideFor: timeblock.overrideFor || null,
		};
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
