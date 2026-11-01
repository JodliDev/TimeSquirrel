import { Inject, Injectable } from "@nestjs/common";
import { Kysely, Selectable, sql } from "kysely";
import colorNames from "color-name";
import nearestColor from "nearest-color";
import { KyselyDatabase } from "../database/definitions";
import { CalDavEntry } from "../database/tables/CalDavEntry";
import { Project } from "../database/tables/Project";
import { buildCalendarResources, CalendarProject, RENDER_VERSION, TimeblockPayload } from "./timeblock-ical";

export const TIMEBLOCKS_TABLE = "timeblocks";
export const PROJECTS_TABLE = "projects";

// Floating times are displayed in the local time of the calendar app, which can be up to 14 hours away from UTC
const FLOATING_TIME_MARGIN = 14 * 60 * 60 * 1000;

const findCssColor = nearestColor.from(Object.fromEntries(
	Object.entries(colorNames).map(([name, [r, g, b]]) => [name, { r, g, b }]),
));

/**
 * Payload of a `projects` SyncEntry (see `client/lib/database/tables.dart`)
 */
export interface ProjectPayload {
	// Local id of the device that created the entry. The client requires it, but ignores its value
	id?: number;
	syncIdHash: string;
	lastChange?: number;
	name: string;
	// ARGB value
	color: number;
}

/**
 * Collects which CalDavEntry rows are affected by a sync
 */
export class CalDavChangeSet {
	readonly groupSyncIdHashes = new Set<string>();
	// Changed projects, null for deleted ones
	readonly projects = new Map<string, ProjectPayload | null>();

	add(tableName: string, payload: { syncIdHash: string; overrideFor?: string | null }): void {
		if(tableName === TIMEBLOCKS_TABLE) {
			this.groupSyncIdHashes.add(payload.overrideFor || payload.syncIdHash);
		}
		else if(tableName === PROJECTS_TABLE) {
			this.projects.set(payload.syncIdHash, payload as ProjectPayload);
		}
	}

	addDeletion(tableName: string, payload: { syncIdHash: string; overrideFor?: string | null }): void {
		if(tableName === PROJECTS_TABLE) {
			this.projects.set(payload.syncIdHash, null);
		}
		else {
			this.add(tableName, payload);
		}
	}

	get isEmpty(): boolean {
		return this.groupSyncIdHashes.size === 0 && this.projects.size === 0;
	}
}

export type CalDavEntryInfo = Pick<Selectable<CalDavEntry>, "syncIdHash" | "syncDate" | "deleted"> & { ics?: string };

/**
 * Returns the CSS color name that is closest to the ARGB [color]
 */
export function toCssColor(color: number): string {
	return findCssColor({ r: (color >> 16) & 0xFF, g: (color >> 8) & 0xFF, b: color & 0xFF }).name;
}

@Injectable()
export class CalDavService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	constructor(db: Kysely<KyselyDatabase>) {
		this.db = db;
	}

	/**
	 * Remembers which CalDavEntry rows are affected by [changes]. They are rebuilt on the next CalDAV request (see {@link ensureEntries}).
	 * Users that never used CalDAV are skipped. Their entries are created on demand.
	 */
	async applyChanges(userId: number, changes: CalDavChangeSet): Promise<void> {
		if(changes.isEmpty || !(await this.hasEntries(userId))) {
			return;
		}
		await this.db.transaction().execute(async trx => {
			for(const [syncIdHash, project] of changes.projects) {
				await trx.deleteFrom("Project").where("userId", "=", userId).where("syncIdHash", "=", syncIdHash).execute();
				if(project) {
					await trx.insertInto("Project").values(this.toProjectRow(userId, project)).execute();
				}
			}
			const pendingChanges = [
				...[...changes.groupSyncIdHashes].map(syncIdHash => ({ userId, tableName: TIMEBLOCKS_TABLE, syncIdHash })),
				...[...changes.projects.keys()].map(syncIdHash => ({ userId, tableName: PROJECTS_TABLE, syncIdHash })),
			];
			await trx.insertInto("CalDavPendingChange").values(pendingChanges).execute();
		});
	}

	/**
	 * Makes sure the CalDavEntry rows of [userId] exist and are up to date (with all pending changes and the current {@link RENDER_VERSION})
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
			await this.rebuildAll(userId);
		}
		else {
			await this.applyPendingChanges(userId);
		}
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
			const start = range.start - FLOATING_TIME_MARGIN;
			query = query.where(eb => eb.or([eb("rangeEnd", "is", null), eb("rangeEnd", ">", start)]));
		}
		if(range?.end != null) {
			query = query.where("rangeStart", "<", range.end + FLOATING_TIME_MARGIN);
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

	/**
	 * Returns the timeblocks of the given groups (timeblocks and their overrides) of [userId], or all timeblocks if [groupSyncIdHashes] is undefined
	 */
	async getTimeblocks(userId: number, groupSyncIdHashes?: string[]): Promise<TimeblockPayload[]> {
		if(groupSyncIdHashes && !groupSyncIdHashes.length) {
			return [];
		}
		const rows = await this.selectPayloads(userId, TIMEBLOCKS_TABLE)
			.$if(!!groupSyncIdHashes, qb => qb.where(eb => eb.or([
				eb("syncIdHash", "in", groupSyncIdHashes!),
				eb(sql<string>`json_extract(payload, '$.overrideFor')`, "in", groupSyncIdHashes!),
			])))
			.execute();
		return rows.map(row => JSON.parse(row.payload) as TimeblockPayload);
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
			.select(["syncIdHash", "name", "cssColor"])
			.where("userId", "=", userId)
			.$if(!!syncIdHashes, qb => qb.where("syncIdHash", "in", syncIdHashes!))
			.execute();
	}

	private selectEntries(userId: number, withIcs: boolean) {
		return this.db
			.selectFrom("CalDavEntry")
			.select(["syncIdHash", "syncDate", "deleted"])
			.$if(withIcs, qb => qb.select("ics"))
			.where("userId", "=", userId);
	}

	private selectPayloads(userId: number, tableName: string) {
		return this.db
			.selectFrom("SyncEntry")
			.select("payload")
			.where("userId", "=", userId)
			.where("tableName", "=", tableName);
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

	private toProjectRow(userId: number, project: ProjectPayload): Omit<Project, "projectId"> {
		return { userId, syncIdHash: project.syncIdHash, name: project.name, color: project.color, cssColor: toCssColor(project.color) };
	}

	/**
	 * Refills the project cache of [userId] and rebuilds all of its CalDavEntry rows
	 */
	private async rebuildAll(userId: number): Promise<void> {
		const projects = (await this.selectPayloads(userId, PROJECTS_TABLE).execute())
			.map(row => this.toProjectRow(userId, JSON.parse(row.payload) as ProjectPayload));
		await this.db.transaction().execute(async trx => {
			await trx.deleteFrom("CalDavPendingChange").where("userId", "=", userId).execute();
			await trx.deleteFrom("Project").where("userId", "=", userId).execute();
			if(projects.length) {
				await trx.insertInto("Project").values(projects).execute();
			}
		});
		await this.rebuild(userId);
	}

	/**
	 * Rebuilds the CalDavEntry rows that are affected by the pending changes of [userId]
	 */
	private async applyPendingChanges(userId: number): Promise<void> {
		const pendingChanges = await this.db
			.selectFrom("CalDavPendingChange")
			.select(["calDavPendingChangeId", "tableName", "syncIdHash"])
			.where("userId", "=", userId)
			.execute();
		if(!pendingChanges.length) {
			return;
		}

		const syncIdHashes = new Set<string>();
		const projectSyncIdHashes = new Set<string>();
		for(const change of pendingChanges) {
			(change.tableName === PROJECTS_TABLE ? projectSyncIdHashes : syncIdHashes).add(change.syncIdHash);
		}
		if(projectSyncIdHashes.size) {
			const rows = await this.db
				.selectFrom("CalDavEntryProject")
				.innerJoin("CalDavEntry", "CalDavEntry.calDavEntryId", "CalDavEntryProject.calDavEntryId")
				.select("CalDavEntry.syncIdHash")
				.distinct()
				.where("CalDavEntry.userId", "=", userId)
				.where("CalDavEntryProject.projectSyncIdHash", "in", [...projectSyncIdHashes])
				.execute();
			rows.forEach(row => syncIdHashes.add(row.syncIdHash));
		}
		await this.rebuild(userId, [...syncIdHashes]);

		// Changes that were added in the meantime stay pending
		const lastId = Math.max(...pendingChanges.map(change => change.calDavPendingChangeId));
		await this.db
			.deleteFrom("CalDavPendingChange")
			.where("userId", "=", userId)
			.where("calDavPendingChangeId", "<=", lastId)
			.execute();
	}

	/**
	 * Regenerates the CalDavEntry rows of the given timeblocks (all timeblocks if [syncIdHashes] is undefined).
	 * Rows whose content did not change keep their syncDate. Rows that are not generated anymore become tombstones.
	 */
	private async rebuild(userId: number, syncIdHashes?: string[]): Promise<void> {
		if(syncIdHashes && !syncIdHashes.length) {
			return;
		}
		const now = Date.now();
		const timeblocks = await this.getTimeblocks(userId, syncIdHashes);
		const projectSyncIdHashes = [...new Set(timeblocks.map(timeblock => timeblock.projectId))];
		const projects = new Map((await this.getProjects(userId, projectSyncIdHashes)).map(project => [project.syncIdHash, project]));
		const resources = buildCalendarResources(timeblocks, projects);

		await this.db.transaction().execute(async trx => {
			const existingEntries = new Map((await trx
				.selectFrom("CalDavEntry")
				.select(["calDavEntryId", "syncIdHash", "ics", "deleted", "renderVersion"])
				.where("userId", "=", userId)
				.$if(!!syncIdHashes, qb => qb.where("syncIdHash", "in", syncIdHashes!))
				.execute()
			).map(row => [row.syncIdHash, row]));

			for(const resource of resources) {
				const existing = existingEntries.get(resource.syncIdHash);
				existingEntries.delete(resource.syncIdHash);
				const values = {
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
