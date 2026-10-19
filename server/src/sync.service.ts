import { Inject, Injectable } from "@nestjs/common";
import { Kysely } from "kysely";
import { KyselyDatabase } from "./database/definitions";
import { ServerResponse } from "./ServerResponse";

export interface SyncPayload {
	syncId: string;
	lastChange: number;
	[key: string]: any;
}

export interface SyncRequest {
	userId?: number;
	token?: string;
	lastSync?: number;
	updates?: Record<string, SyncPayload[]>;
}

@Injectable()
export class SyncService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	constructor(db: Kysely<KyselyDatabase>) {
		this.db = db;
	}

	async sync(body: SyncRequest): Promise<ServerResponse> {
		const { userId, token, lastSync, updates } = body;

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

		if (updates && typeof updates === "object") {
			for (const [tableName, payloadList] of Object.entries(updates)) {
				if (!Array.isArray(payloadList)) continue;

				for (const item of payloadList) {
					if (!item || typeof item.syncId !== "string" || !item.syncId) continue;

					const itemLastChange =
						typeof item.lastChange === "string"
							? (isNaN(Number(item.lastChange))
									? new Date(item.lastChange).getTime()
									: Number(item.lastChange))
							: Number(item.lastChange || 0);

					const existingEntry = await this.db
						.selectFrom("SyncEntry")
						.selectAll()
						.where("syncId", "=", item.syncId)
						.executeTakeFirst();

					const payloadJson = typeof item === "string" ? item : JSON.stringify(item);

					if (existingEntry) {
						const existingLastChange =
							(existingEntry.lastChange as unknown) instanceof Date
								? ((existingEntry.lastChange as unknown) as Date).getTime()
								: Number(existingEntry.lastChange || 0);

						if (existingLastChange < itemLastChange) {
							await this.db
								.updateTable("SyncEntry")
								.set({
									userId,
									tableName,
									lastSync: now,
									lastChange: itemLastChange,
									payload: payloadJson,
								})
								.where("syncId", "=", item.syncId)
								.execute();
						}
					} else {
						await this.db
							.insertInto("SyncEntry")
							.values({
								syncId: item.syncId,
								userId,
								tableName,
								lastSync: now,
								lastChange: itemLastChange,
								payload: payloadJson,
							})
							.execute();
					}
				}
			}
		}

		const reqLastSync =
			typeof lastSync === "string"
				? (isNaN(Number(lastSync)) ? new Date(lastSync).getTime() : Number(lastSync))
				: Number(lastSync || 0);

		const updatedEntries = await this.db
			.selectFrom("SyncEntry")
			.select(["payload"])
			.where("userId", "=", userId)
			.where("lastSync", ">", reqLastSync)
			.execute();

		return {
			success: true,
			data: updatedEntries.map((entry) => entry.payload),
		};
	}
}
