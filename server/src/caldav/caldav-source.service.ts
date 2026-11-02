import { Inject, Injectable } from "@nestjs/common";
import { Kysely, sql } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { PROJECTS_TABLE, TIMEBLOCKS_TABLE } from "../sync-tables";
import { CalendarProject, ProjectPayload } from "./project";
import { TimeblockPayload } from "./timeblock";

/**
 * A timeblock with its overrides, or an override with the timeblock it belongs to
 */
export interface TimeblockGroup {
	// The requested timeblock or override, undefined if it does not exist
	entry?: TimeblockPayload;
	// The timeblock of [entry] if it is an override (undefined if that timeblock does not exist)
	parent?: TimeblockPayload;
	// [entry] and its overrides
	entries: TimeblockPayload[];
}

/**
 * Reads the data that CalDAV resources are generated from: the payloads in `SyncEntry` and the `Project` cache
 */
@Injectable()
export class CalDavSourceService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	constructor(db: Kysely<KyselyDatabase>) {
		this.db = db;
	}

	/**
	 * Returns the timeblocks of the given groups (timeblocks and their overrides) of [userId], or all timeblocks if [groupSyncIdHashes] is undefined
	 */
	async getTimeblocks(userId: number, groupSyncIdHashes?: string[]): Promise<TimeblockPayload[]> {
		if(groupSyncIdHashes && !groupSyncIdHashes.length) {
			return [];
		}
		const rows = await this.db
			.selectFrom("SyncEntry")
			.select("payload")
			.where("userId", "=", userId)
			.where("tableName", "=", TIMEBLOCKS_TABLE)
			.$if(!!groupSyncIdHashes, qb => qb.where(eb => eb.or([
				eb("syncIdHash", "in", groupSyncIdHashes!),
				eb(sql<string>`json_extract(payload, '$.overrideFor')`, "in", groupSyncIdHashes!),
			])))
			.execute();
		return rows.map(row => JSON.parse(row.payload) as TimeblockPayload);
	}

	/**
	 * Returns the timeblock or override [syncIdHash] of [userId] with its overrides, and its timeblock if it is an override
	 */
	async getGroup(userId: number, syncIdHash: string): Promise<TimeblockGroup> {
		const entries = await this.getTimeblocks(userId, [syncIdHash]);
		const entry = entries.find(candidate => candidate.syncIdHash === syncIdHash);
		const parent = entry?.overrideFor
			? (await this.getTimeblocks(userId, [entry.overrideFor])).find(candidate => candidate.syncIdHash === entry.overrideFor)
			: undefined;
		return { entry, parent, entries };
	}

	/**
	 * Returns the syncIdHashes of all groups (timeblocks and their overrides) of [userId] that contain timeblocks of the given projects
	 */
	async getGroupsOfProjects(userId: number, projectSyncIdHashes: string[]): Promise<string[]> {
		if(!projectSyncIdHashes.length) {
			return [];
		}
		const rows = await this.db
			.selectFrom("SyncEntry")
			.select(sql<string>`coalesce(json_extract(payload, '$.overrideFor'), syncIdHash)`.as("groupSyncIdHash"))
			.distinct()
			.where("userId", "=", userId)
			.where("tableName", "=", TIMEBLOCKS_TABLE)
			.where(sql<string>`json_extract(payload, '$.projectId')`, "in", projectSyncIdHashes)
			.execute();
		return rows.map(row => row.groupSyncIdHash);
	}

	/**
	 * Returns the cached projects of [userId] with the given [syncIdHashes], or all projects if [syncIdHashes] is undefined
	 */
	async getProjects(userId: number, syncIdHashes?: string[]): Promise<CalendarProject[]> {
		if(syncIdHashes && !syncIdHashes.length) {
			return [];
		}
		return this.db
			.selectFrom("Project")
			.select(["syncIdHash", "name", "color"])
			.where("userId", "=", userId)
			.$if(!!syncIdHashes, qb => qb.where("syncIdHash", "in", syncIdHashes!))
			.execute();
	}

	/**
	 * Returns the synced payload of the project [syncIdHash] of [userId]
	 */
	async getProjectPayload(userId: number, syncIdHash: string): Promise<ProjectPayload | undefined> {
		const row = await this.db
			.selectFrom("SyncEntry")
			.select("payload")
			.where("userId", "=", userId)
			.where("tableName", "=", PROJECTS_TABLE)
			.where("syncIdHash", "=", syncIdHash)
			.executeTakeFirst();
		return row && JSON.parse(row.payload) as ProjectPayload;
	}

	/**
	 * Returns true if [userId] has a synced entry (of any table) with [syncIdHash]
	 */
	async syncEntryExists(userId: number, syncIdHash: string): Promise<boolean> {
		const row = await this.db
			.selectFrom("SyncEntry")
			.select("syncId")
			.where("userId", "=", userId)
			.where("syncIdHash", "=", syncIdHash)
			.executeTakeFirst();
		return !!row;
	}
}
