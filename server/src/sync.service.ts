import { Inject, Injectable } from "@nestjs/common";
import { Kysely, Selectable } from "kysely";
import { KyselyDatabase } from "./database/definitions";
import { Deletion } from "./database/tables/Deletion";
import { ServerResponse } from "./ServerResponse";
import { UserService } from "./user.service";
import { CalDavChangeSet, CalDavService } from "./caldav/caldav.service";
import { PROJECTS_TABLE, RECORDINGS_TABLE, TASKS_TABLE, TIMEBLOCKS_TABLE } from "./sync-tables";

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

/**
 * Returns a payload value as value of a text column (references to other entries are syncIdHashes)
 */
function toColumnValue(value: unknown): string | null {
	return value === null || value === undefined || value === "" ? null : String(value);
}

export function createPayloadMap(): {[key: string]: string[]} {
	return {
		[PROJECTS_TABLE]: [],
		[TIMEBLOCKS_TABLE]: [],
		[RECORDINGS_TABLE]: [],
		[TASKS_TABLE]: [],
	};
}

@Injectable()
export class SyncService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	@Inject(UserService)
	private readonly userService: UserService;
	
	@Inject(CalDavService)
	private readonly calDavService: CalDavService;
	
	constructor(db: Kysely<KyselyDatabase>, userService: UserService, calDavService: CalDavService) {
		this.db = db;
		this.userService = userService;
		this.calDavService = calDavService;
	}

	async sync(body: SyncRequest): Promise<ServerResponse> {
		const { userId, token, lastSync, updates, deletions } = body;
		const now = Date.now();
		
		if(!userId || !(await this.userService.checkSession(userId, token))) {
			return {
				success: false,
				message: "errorNoPermission",
			};
		}

		const loadedDeletions = await this.db
			.selectFrom("Deletion")
			.selectAll()
			.where("userId", "=", userId)
			.where("syncDate", ">", lastSync ?? 0)
			.execute();

		const loadedUpdates = await this.db
			.selectFrom("SyncEntry")
			.select(["payload", "tableName"])
			.where("userId", "=", userId)
			.where("syncDate", ">", lastSync ?? 0)
			.orderBy("syncId")
			.execute();
		
		await this.applyChanges(userId, updates, deletions, now);

		await this.db
			.updateTable("Session")
			.set({
				lastSync: now,
				expires: this.userService.getNewExpiry(),
			})
			.where("userId", "=", userId)
			.where("token", "=", token!)
			.execute();

		await this.cleanupLoadedDeletions(userId, loadedDeletions);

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

	/**
	 * Stores [updates] and [deletions] of [userId], so they are sent to all devices on their next sync
	 */
	async applyChanges(
		userId: number,
		updates: Record<string, SyncPayload[]> | undefined,
		deletions: DeletionEntry[] | undefined,
		now: number
	): Promise<void> {
		await this.db.transaction().execute(async trx => {
			const calDavChanges = new CalDavChangeSet();
			await this.processDeletions(trx, userId, deletions, now, calDavChanges);
			await this.processUpdates(trx, userId, updates, now, calDavChanges);
			await this.calDavService.applyChanges(trx, userId, calDavChanges);
		});
	}

	private async processDeletions(
		db: Kysely<KyselyDatabase>,
		userId: number,
		deletions: DeletionEntry[] | undefined,
		now: number,
		calDavChanges: CalDavChangeSet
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
				.select(["syncIdHash", "projectId", "overrideFor", "calDavResourceId"])
				.where("userId", "=", userId)
				.where("tableName", "=", entry.table)
				.where("syncIdHash", "=", entry.syncIdHash)
				.executeTakeFirst();
			calDavChanges.addDeletion(entry.table, entry.syncIdHash, deletedEntry);

			await db
				.deleteFrom("SyncEntry")
				.where("userId", "=", userId)
				.where("tableName", "=", entry.table)
				.where("syncIdHash", "=", entry.syncIdHash)
				.execute();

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
					})
					.execute();
			}
		}
	}

	private async processUpdates(
		db: Kysely<KyselyDatabase>,
		userId: number,
		updates: Record<string, SyncPayload[]> | undefined,
		now: number,
		calDavChanges: CalDavChangeSet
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
				const columns = {
					tableName,
					syncDate: now,
					lastChange: itemLastChange,
					payload: payloadJson,
					projectId: toColumnValue(item.projectId),
					overrideFor: toColumnValue(item.overrideFor),
				};

				const existingEntry = await db
					.selectFrom("SyncEntry")
					.selectAll()
					.where("userId", "=", userId)
					.where("syncIdHash", "=", item.syncIdHash)
					.executeTakeFirst();

				if (existingEntry) {
					if (existingEntry.lastChange < itemLastChange) {
						calDavChanges.add(tableName, item, existingEntry);
						await db
							.updateTable("SyncEntry")
							.set(columns)
							.where("userId", "=", userId)
							.where("syncIdHash", "=", item.syncIdHash)
							.execute();
					}
				} else {
					calDavChanges.add(tableName, item);
					await db
						.insertInto("SyncEntry")
						.values({ syncIdHash: item.syncIdHash, userId, ...columns })
						.execute();
				}
			}
		}
	}

	private async cleanupLoadedDeletions(
		userId: number,
		loadedDeletions: Selectable<Deletion>[]
	): Promise<void> {
		for (const deletion of loadedDeletions) {
			const olderSession = await this.db
				.selectFrom("Session")
				.select(["sessionId"])
				.where("userId", "=", userId)
				// CalDAV sessions do not use the Deletion table
				.where("calDav", "=", false)
				.where((eb) =>
					eb.or([
						eb("lastSync", "<", deletion.syncDate),
						eb("lastSync", "is", null),
					])
				)
				.executeTakeFirst();

			if (!olderSession) {
				await this.db
					.deleteFrom("Deletion")
					.where("deletionId", "=", deletion.deletionId)
					.execute();
			}
		}
	}
}
