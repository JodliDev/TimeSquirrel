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
			for (const tableName in updates) {
				const payloadList = updates[tableName];
				if (!Array.isArray(payloadList)) {
					continue;
				}

				for (const item of payloadList) {
					if (!item || typeof item.syncId !== "string" || !item.syncId) continue;

					const itemLastChange = item?.lastChange ?? 0;
					const payloadJson = JSON.stringify(item);

					const existingEntry = await this.db
						.selectFrom("SyncEntry")
						.selectAll()
						.where("syncId", "=", item.syncId)
						.executeTakeFirst();

					if (existingEntry) {
						if (existingEntry.lastChange < itemLastChange) {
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

		const updatedEntries = await this.db
			.selectFrom("SyncEntry")
			.select(["payload", "tableName"])
			.where("userId", "=", userId)
			.where("lastSync", ">", lastSync ?? 0)
			.orderBy("syncId")
			.execute();
		
		const payload = createPayloadMap();
		for (const entry of updatedEntries) {
			const tableName = entry.tableName;
			payload[tableName].push(entry.payload);
		}
		return {
			success: true,
			data: payload,
		};
	}
}
