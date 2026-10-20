import { Inject, Injectable } from "@nestjs/common";
import { Kysely, Selectable } from "kysely";
import { KyselyDatabase } from "./database/definitions";
import { Deletion } from "./database/tables/Deletion";
import { ServerResponse } from "./ServerResponse";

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

export function createPayloadMap(): {[key: string]: string[]} {
	return {
		project: [],
		timeblock: [],
		recording: [],
	};
}

@Injectable()
export class SyncService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	constructor(db: Kysely<KyselyDatabase>) {
		this.db = db;
	}

	async sync(body: SyncRequest): Promise<ServerResponse> {
		const { userId, token, lastSync, updates, deletions } = body;

		if (!userId || !token) {
			return {
				success: false,
				message: "errorNoPermission",
			};
		}

		const session = await this.db
			.selectFrom("Session")
			.select(["expires"])
			.where("userId", "=", userId)
			.where("token", "=", token)
			.executeTakeFirst();

		const now = Date.now();

		if (!session || (session.expires || 0) <= now) {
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

		const updatedEntries = await this.db
			.selectFrom("SyncEntry")
			.select(["payload", "tableName"])
			.where("userId", "=", userId)
			.where("syncDate", ">", lastSync ?? 0)
			.orderBy("syncId")
			.execute();

		await this.processDeletions(userId, deletions, now);
		await this.processUpdates(userId, updates, now);

		await this.db
			.updateTable("Session")
			.set({
				lastSync: now,
			})
			.where("userId", "=", userId)
			.where("token", "=", token)
			.execute();

		await this.cleanupLoadedDeletions(userId, loadedDeletions);

		const updatesPayload = createPayloadMap();
		for (const entry of updatedEntries) {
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

			await this.db
				.deleteFrom("SyncEntry")
				.where("userId", "=", userId)
				.where("tableName", "=", entry.table)
				.where("syncIdHash", "=", entry.syncIdHash)
				.execute();

			const existingDeletion = await this.db
				.selectFrom("Deletion")
				.selectAll()
				.where("userId", "=", userId)
				.where("tableName", "=", entry.table)
				.where("syncIdHash", "=", entry.syncIdHash)
				.executeTakeFirst();

			if (!existingDeletion) {
				await this.db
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

				const existingEntry = await this.db
					.selectFrom("SyncEntry")
					.selectAll()
					.where("userId", "=", userId)
					.where("syncIdHash", "=", item.syncIdHash)
					.executeTakeFirst();

				if (existingEntry) {
					if (existingEntry.lastChange < itemLastChange) {
						await this.db
							.updateTable("SyncEntry")
							.set({
								userId,
								tableName,
								syncDate: now,
								lastChange: itemLastChange,
								payload: payloadJson,
							})
							.where("userId", "=", userId)
							.where("syncIdHash", "=", item.syncIdHash)
							.execute();
					}
				} else {
					await this.db
						.insertInto("SyncEntry")
						.values({
							syncIdHash: item.syncIdHash,
							userId,
							tableName,
							syncDate: now,
							lastChange: itemLastChange,
							payload: payloadJson,
						})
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
