import { Inject, Injectable } from "@nestjs/common";
import { Kysely, Selectable, sql } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { CalDavEntry } from "../database/tables/CalDavEntry";
import { buildCalendarResources, ProjectPayload, RENDER_VERSION, TimeblockPayload } from "./timeblock-ical";

export const TIMEBLOCKS_TABLE = "timeblocks";
export const PROJECTS_TABLE = "projects";

/**
 * Collects which CalDavEntry rows are affected by a sync
 */
export class CalDavChangeSet {
	readonly groupSyncIdHashes = new Set<string>();
	readonly projectSyncIdHashes = new Set<string>();

	add(tableName: string, payload: { syncIdHash: string; overrideFor?: string | null }): void {
		if(tableName === TIMEBLOCKS_TABLE) {
			this.groupSyncIdHashes.add(payload.overrideFor || payload.syncIdHash);
		}
		else if(tableName === PROJECTS_TABLE) {
			this.projectSyncIdHashes.add(payload.syncIdHash);
		}
	}

	get isEmpty(): boolean {
		return this.groupSyncIdHashes.size === 0 && this.projectSyncIdHashes.size === 0;
	}
}

export type CalDavEntryInfo = Pick<Selectable<CalDavEntry>, "syncIdHash" | "syncDate" | "deleted"> & { ics?: string };

@Injectable()
export class CalDavService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	constructor(db: Kysely<KyselyDatabase>) {
		this.db = db;
	}

	/**
	 * Updates all CalDavEntry rows affected by [changes].
	 * Users that never used CalDAV (or whose entries were invalidated) are skipped. Their entries are created on demand by {@link ensureEntries}.
	 */
	async applyChanges(userId: number, changes: CalDavChangeSet): Promise<void> {
		if(changes.isEmpty || !(await this.hasEntries(userId))) {
			return;
		}
		const groupSyncIdHashes = new Set(changes.groupSyncIdHashes);
		if(changes.projectSyncIdHashes.size) {
			const rows = await this.db
				.selectFrom("CalDavEntryProject")
				.innerJoin("CalDavEntry", "CalDavEntry.calDavEntryId", "CalDavEntryProject.calDavEntryId")
				.select("CalDavEntry.groupSyncIdHash")
				.distinct()
				.where("CalDavEntry.userId", "=", userId)
				.where("CalDavEntryProject.projectSyncIdHash", "in", [...changes.projectSyncIdHashes])
				.execute();
			rows.forEach(row => groupSyncIdHashes.add(row.groupSyncIdHash));
		}
		await this.rebuild(userId, [...groupSyncIdHashes]);
	}

	/**
	 * Makes sure the CalDavEntry rows of [userId] exist and are up to date with the current {@link RENDER_VERSION}
	 */
	async ensureEntries(userId: number): Promise<void> {
		const result = await this.db
			.selectFrom("CalDavEntry")
			.select([
				eb => eb.fn.countAll<number>().as("total"),
				eb => eb.fn.countAll<number>().filterWhere("renderVersion", "!=", RENDER_VERSION).as("outdated"),
			])
			.where("userId", "=", userId)
			.executeTakeFirstOrThrow();
		if(Number(result.total) === 0 || Number(result.outdated) > 0) {
			await this.rebuild(userId);
		}
	}

	/**
	 * Removes all CalDavEntry rows of [userId] (they will be regenerated on demand)
	 * and invalidates all sync tokens that were handed out to CalDAV clients.
	 */
	async invalidateEntries(userId: number): Promise<void> {
		await this.db.transaction().execute(async trx => {
			await trx
				.deleteFrom("CalDavEntryProject")
				.where("calDavEntryId", "in", eb => eb.selectFrom("CalDavEntry").select("calDavEntryId").where("userId", "=", userId))
				.execute();
			await trx.deleteFrom("CalDavEntry").where("userId", "=", userId).execute();
			await trx
				.updateTable("Session")
				.set({ lastSync: Date.now() })
				.where("userId", "=", userId)
				.where("calDav", "=", true)
				.execute();
		});
	}

	/**
	 * Returns the current sync token of the calendar of [userId] (the newest syncDate of its entries)
	 */
	async getSyncToken(userId: number): Promise<number> {
		const result = await this.db
			.selectFrom("CalDavEntry")
			.select(eb => eb.fn.max("syncDate").as("syncToken"))
			.where("userId", "=", userId)
			.executeTakeFirst();
		return Number(result?.syncToken ?? 0);
	}

	/**
	 * Returns all existing entries of [userId]. When [range] is set, only entries that can have occurrences inside it are returned.
	 */
	async getEntries(userId: number, withIcs: boolean, range?: { start?: number; end?: number }): Promise<CalDavEntryInfo[]> {
		let query = this.selectEntries(userId, withIcs)
			.where("deleted", "=", false);
		if(range?.start != null) {
			query = query.where(eb => eb.or([eb("rangeEnd", "is", null), eb("rangeEnd", ">", range.start!)]));
		}
		if(range?.end != null) {
			query = query.where("rangeStart", "<", range.end);
		}
		return query.orderBy("syncIdHash").execute();
	}

	/**
	 * Returns the entries of [userId] with the given [syncIdHashes], including tombstones
	 */
	async getEntriesBySyncIdHash(userId: number, syncIdHashes: string[], withIcs: boolean): Promise<CalDavEntryInfo[]> {
		if(!syncIdHashes.length) {
			return [];
		}
		return this.selectEntries(userId, withIcs)
			.where("syncIdHash", "in", syncIdHashes)
			.execute();
	}

	/**
	 * Returns all entries of [userId] (including tombstones) that changed after [syncToken]
	 */
	async getChangedEntries(userId: number, syncToken: number, withIcs: boolean): Promise<CalDavEntryInfo[]> {
		return this.selectEntries(userId, withIcs)
			.where("syncDate", ">", syncToken)
			.orderBy("syncIdHash")
			.execute();
	}

	private selectEntries(userId: number, withIcs: boolean) {
		return this.db
			.selectFrom("CalDavEntry")
			.select(["syncIdHash", "syncDate", "deleted"])
			.$if(withIcs, qb => qb.select("ics"))
			.where("userId", "=", userId);
	}

	private async hasEntries(userId: number): Promise<boolean> {
		const row = await this.db
			.selectFrom("CalDavEntry")
			.select("calDavEntryId")
			.where("userId", "=", userId)
			.limit(1)
			.executeTakeFirst();
		return !!row;
	}

	/**
	 * Regenerates the CalDavEntry rows of the given timeblock groups (all groups if [groupSyncIdHashes] is undefined).
	 * Rows whose content did not change keep their syncDate. Rows that are not generated anymore become tombstones.
	 */
	private async rebuild(userId: number, groupSyncIdHashes?: string[]): Promise<void> {
		if(groupSyncIdHashes && !groupSyncIdHashes.length) {
			return;
		}
		const now = Date.now();

		let timeblockQuery = this.db
			.selectFrom("SyncEntry")
			.select("payload")
			.where("userId", "=", userId)
			.where("tableName", "=", TIMEBLOCKS_TABLE);
		if(groupSyncIdHashes) {
			timeblockQuery = timeblockQuery.where(eb => eb.or([
				eb("syncIdHash", "in", groupSyncIdHashes),
				eb(sql<string>`json_extract(payload, '$.overrideFor')`, "in", groupSyncIdHashes),
			]));
		}
		const timeblocks = (await timeblockQuery.execute()).map(row => JSON.parse(row.payload) as TimeblockPayload);

		const projectSyncIdHashes = [...new Set(timeblocks.map(timeblock => timeblock.projectId))];
		const projects = new Map<string, ProjectPayload>();
		if(projectSyncIdHashes.length) {
			const projectRows = await this.db
				.selectFrom("SyncEntry")
				.select("payload")
				.where("userId", "=", userId)
				.where("tableName", "=", PROJECTS_TABLE)
				.where("syncIdHash", "in", projectSyncIdHashes)
				.execute();
			for(const row of projectRows) {
				const project = JSON.parse(row.payload) as ProjectPayload;
				projects.set(project.syncIdHash, project);
			}
		}

		const user = await this.db
			.selectFrom("User")
			.select("timezone")
			.where("userId", "=", userId)
			.executeTakeFirst();
		const resources = buildCalendarResources(timeblocks, projects, user?.timezone ?? "");

		await this.db.transaction().execute(async trx => {
			let existingQuery = trx
				.selectFrom("CalDavEntry")
				.select(["calDavEntryId", "syncIdHash", "ics", "deleted", "renderVersion"])
				.where("userId", "=", userId);
			if(groupSyncIdHashes) {
				existingQuery = existingQuery.where(eb => eb.or([
					eb("groupSyncIdHash", "in", groupSyncIdHashes),
					eb("syncIdHash", "in", resources.map(resource => resource.syncIdHash)),
				]));
			}
			const existingEntries = new Map((await existingQuery.execute()).map(row => [row.syncIdHash, row]));

			for(const resource of resources) {
				const existing = existingEntries.get(resource.syncIdHash);
				existingEntries.delete(resource.syncIdHash);
				const values = {
					groupSyncIdHash: resource.groupSyncIdHash,
					ics: resource.ics,
					deleted: false,
					syncDate: now,
					rangeStart: resource.rangeStart,
					rangeEnd: resource.rangeEnd,
					renderVersion: RENDER_VERSION,
				};

				let calDavEntryId: number;
				if(existing) {
					if(!existing.deleted && existing.ics === resource.ics && existing.renderVersion === RENDER_VERSION) {
						continue;
					}
					calDavEntryId = existing.calDavEntryId;
					await trx.updateTable("CalDavEntry").set(values).where("calDavEntryId", "=", calDavEntryId).execute();
					await trx.deleteFrom("CalDavEntryProject").where("calDavEntryId", "=", calDavEntryId).execute();
				}
				else {
					const inserted = await trx
						.insertInto("CalDavEntry")
						.values({ userId, syncIdHash: resource.syncIdHash, ...values })
						.returning("calDavEntryId")
						.executeTakeFirstOrThrow();
					calDavEntryId = inserted.calDavEntryId;
				}
				if(resource.projectSyncIdHashes.length) {
					await trx
						.insertInto("CalDavEntryProject")
						.values(resource.projectSyncIdHashes.map(projectSyncIdHash => ({ calDavEntryId, projectSyncIdHash })))
						.execute();
				}
			}

			// Everything that was not generated again is gone
			const removedIds = [...existingEntries.values()].filter(row => !row.deleted).map(row => row.calDavEntryId);
			if(removedIds.length) {
				await trx.deleteFrom("CalDavEntryProject").where("calDavEntryId", "in", removedIds).execute();
				await trx
					.updateTable("CalDavEntry")
					.set({ ics: "", deleted: true, syncDate: now, rangeStart: null, rangeEnd: null, renderVersion: RENDER_VERSION })
					.where("calDavEntryId", "in", removedIds)
					.execute();
			}

			await this.pruneTombstones(trx, userId);
		});
	}

	/**
	 * Removes tombstones that all CalDAV sessions of [userId] have already synced past
	 */
	private async pruneTombstones(db: Kysely<KyselyDatabase>, userId: number): Promise<void> {
		const result = await db
			.selectFrom("Session")
			.select(eb => eb.fn.min("lastSync").as("lastSync"))
			.where("userId", "=", userId)
			.where("calDav", "=", true)
			.executeTakeFirst();
		// Without any CalDAV sessions, nobody needs the tombstones
		const syncedUntil = result?.lastSync == null ? Number.MAX_SAFE_INTEGER : Number(result.lastSync);
		await db
			.deleteFrom("CalDavEntry")
			.where("userId", "=", userId)
			.where("deleted", "=", true)
			.where("syncDate", "<=", syncedUntil)
			.execute();
	}
}
