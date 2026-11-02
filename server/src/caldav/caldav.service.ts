import { Inject, Injectable } from "@nestjs/common";
import { Kysely, Selectable, sql } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { CalDavEntry } from "../database/tables/CalDavEntry";
import { Project } from "../database/tables/Project";
import { PROJECTS_TABLE, TIMEBLOCKS_TABLE } from "../sync-tables";
import { CalendarProject, ProjectPayload } from "./project";
import { TimeblockPayload } from "./timeblock";
import { buildCalendarResources } from "./timeblock-ical";

// Floating times are displayed in the local time of the calendar app, which can be up to 14 hours away from UTC
const FLOATING_TIME_MARGIN = 14 * 60 * 60 * 1000;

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
 * A project and the current sync token of its calendar
 */
export interface ProjectCalendar extends CalendarProject {
	syncToken: number;
}

@Injectable()
export class CalDavService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	constructor(db: Kysely<KyselyDatabase>) {
		this.db = db;
	}

	/**
	 * Updates the project cache and remembers which CalDavEntry rows are affected by [changes].
	 * They are rebuilt on the next CalDAV request (see {@link ensureEntries}).
	 * Users that never used CalDAV have no pending changes. Their entries are created on demand.
	 */
	async applyChanges(userId: number, changes: CalDavChangeSet): Promise<void> {
		if(changes.isEmpty) {
			return;
		}
		const hasEntries = await this.hasEntries(userId);
		await this.db.transaction().execute(async trx => {
			for(const [syncIdHash, project] of changes.projects) {
				await trx.deleteFrom("Project").where("userId", "=", userId).where("syncIdHash", "=", syncIdHash).execute();
				if(project) {
					await trx.insertInto("Project").values(this.toProjectRow(userId, project)).execute();
				}
			}
			if(!hasEntries) {
				return;
			}
			const pendingChanges = [
				...[...changes.groupSyncIdHashes].map(syncIdHash => ({ userId, tableName: TIMEBLOCKS_TABLE, syncIdHash })),
				...[...changes.projects.keys()].map(syncIdHash => ({ userId, tableName: PROJECTS_TABLE, syncIdHash })),
			];
			await trx.insertInto("CalDavPendingChange").values(pendingChanges).execute();
		});
	}

	/**
	 * Makes sure the CalDavEntry rows of [userId] exist and contain all pending changes
	 */
	async ensureEntries(userId: number): Promise<void> {
		if(await this.hasEntries(userId)) {
			await this.applyPendingChanges(userId);
		}
		else {
			await this.db.deleteFrom("CalDavPendingChange").where("userId", "=", userId).execute();
			await this.rebuild(userId);
		}
	}

	/**
	 * Returns the projects of [userId] (or only the one with [projectSyncIdHash]) with the sync tokens of their calendars
	 * (the newest syncDate of their entries)
	 */
	async getCalendars(userId: number, projectSyncIdHash?: string): Promise<ProjectCalendar[]> {
		const projects = await this.getProjects(userId, projectSyncIdHash !== undefined ? [projectSyncIdHash] : undefined);
		if(!projects.length) {
			return [];
		}
		const syncTokens = await this.db
			.selectFrom("CalDavEntry")
			.select(eb => ["calendarId", eb.fn.max("syncDate").as("syncToken")])
			.where("userId", "=", userId)
			.where("calendarId", "in", projects.map(project => project.syncIdHash))
			.groupBy("calendarId")
			.execute();
		const syncTokenMap = new Map(syncTokens.map(row => [row.calendarId, Number(row.syncToken ?? 0)]));
		return projects
			.map(project => ({ ...project, syncToken: syncTokenMap.get(project.syncIdHash) ?? 0 }))
			.sort((a, b) => a.name.localeCompare(b.name));
	}

	/**
	 * Returns all existing entries in the calendar [calendarId] of [userId].
	 * When [range] is set, only entries that can have occurrences inside it are returned.
	 */
	async getEntries(userId: number, calendarId: string, withIcs: boolean, range?: { start?: number; end?: number }): Promise<CalDavEntryInfo[]> {
		let query = this.selectEntries(userId, calendarId, withIcs)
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
	 * Returns the entry [syncIdHash] in the calendar [calendarId] of [userId], including tombstones
	 */
	async getEntry(userId: number, calendarId: string, syncIdHash: string, withIcs: boolean): Promise<CalDavEntryInfo | undefined> {
		return this.selectEntries(userId, calendarId, withIcs)
			.where("syncIdHash", "=", syncIdHash)
			.executeTakeFirst();
	}

	/**
	 * Returns all entries in the calendar [calendarId] of [userId] (including tombstones) that changed after [syncToken]
	 */
	async getChangedEntries(userId: number, calendarId: string, syncToken: number, withIcs: boolean): Promise<CalDavEntryInfo[]> {
		return this.selectEntries(userId, calendarId, withIcs)
			.where("syncDate", ">", syncToken)
			.orderBy("syncIdHash")
			.execute();
	}

	/**
	 * Returns how far the CalDAV session [sessionId] has synced the calendar [calendarId], 0 if it never did
	 */
	async getSessionSyncDate(sessionId: number, calendarId: string): Promise<number> {
		const row = await this.db
			.selectFrom("CalDavSyncState")
			.select("lastSync")
			.where("sessionId", "=", sessionId)
			.where("calendarId", "=", calendarId)
			.executeTakeFirst();
		return Number(row?.lastSync ?? 0);
	}

	/**
	 * Remembers that the CalDAV session [sessionId] has synced the calendar [calendarId] until [syncDate], so tombstones can be pruned
	 */
	async setSessionSyncDate(sessionId: number, calendarId: string, syncDate: number): Promise<void> {
		const updated = await this.db
			.updateTable("CalDavSyncState")
			.set({ lastSync: syncDate })
			.where("sessionId", "=", sessionId)
			.where("calendarId", "=", calendarId)
			.executeTakeFirst();
		if(!Number(updated.numUpdatedRows)) {
			await this.db.insertInto("CalDavSyncState").values({ sessionId, calendarId, lastSync: syncDate }).execute();
		}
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

	private selectEntries(userId: number, calendarId: string, withIcs: boolean) {
		return this.db
			.selectFrom("CalDavEntry")
			.select(["syncIdHash", "syncDate", "deleted"])
			.$if(withIcs, qb => qb.select("ics"))
			.where("userId", "=", userId)
			.where("calendarId", "=", calendarId);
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
		return { userId, syncIdHash: project.syncIdHash, name: project.name, color: project.color };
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

		const groupSyncIdHashes = new Set<string>();
		const projectSyncIdHashes: string[] = [];
		for(const change of pendingChanges) {
			if(change.tableName === PROJECTS_TABLE) {
				projectSyncIdHashes.push(change.syncIdHash);
			}
			else {
				groupSyncIdHashes.add(change.syncIdHash);
			}
		}
		if(projectSyncIdHashes.length) {
			// Everything that is (or was) shown in the calendars of the changed projects
			(await this.getGroupsOfProjects(userId, projectSyncIdHashes)).forEach(syncIdHash => groupSyncIdHashes.add(syncIdHash));
			const rows = await this.db
				.selectFrom("CalDavEntry")
				.select("groupSyncIdHash")
				.distinct()
				.where("userId", "=", userId)
				.where("deleted", "=", false)
				.where("calendarId", "in", projectSyncIdHashes)
				.execute();
			rows.forEach(row => groupSyncIdHashes.add(row.groupSyncIdHash));
		}
		await this.rebuild(userId, [...groupSyncIdHashes]);

		// Changes that were added in the meantime stay pending
		const lastId = Math.max(...pendingChanges.map(change => change.calDavPendingChangeId));
		await this.db
			.deleteFrom("CalDavPendingChange")
			.where("userId", "=", userId)
			.where("calDavPendingChangeId", "<=", lastId)
			.execute();
	}

	/**
	 * Regenerates the CalDavEntry rows of the given groups (all timeblocks if [groupSyncIdHashes] is undefined).
	 * Rows whose content did not change keep their syncDate. Rows that are not generated anymore become tombstones.
	 */
	private async rebuild(userId: number, groupSyncIdHashes?: string[]): Promise<void> {
		if(groupSyncIdHashes && !groupSyncIdHashes.length) {
			return;
		}
		const now = Date.now();
		const timeblocks = await this.getTimeblocks(userId, groupSyncIdHashes);
		const projects = new Map((await this.getProjects(userId)).map(project => [project.syncIdHash, project]));
		const resources = buildCalendarResources(timeblocks, projects);
		const toKey = (entry: { calendarId: string; syncIdHash: string }) => `${entry.calendarId}/${entry.syncIdHash}`;

		await this.db.transaction().execute(async trx => {
			const existingEntries = new Map((await trx
				.selectFrom("CalDavEntry")
				.select(["calDavEntryId", "calendarId", "syncIdHash", "ics", "deleted"])
				.where("userId", "=", userId)
				.$if(!!groupSyncIdHashes, qb => qb.where("groupSyncIdHash", "in", groupSyncIdHashes!))
				.execute()
			).map(row => [toKey(row), row]));

			for(const resource of resources) {
				const existing = existingEntries.get(toKey(resource));
				existingEntries.delete(toKey(resource));
				const values = {
					groupSyncIdHash: resource.groupSyncIdHash,
					ics: resource.ics,
					deleted: false,
					syncDate: now,
					rangeStart: resource.rangeStart,
					rangeEnd: resource.rangeEnd,
				};
				if(!existing) {
					await trx
						.insertInto("CalDavEntry")
						.values({ userId, calendarId: resource.calendarId, syncIdHash: resource.syncIdHash, ...values })
						.execute();
				}
				else if(existing.deleted || existing.ics !== resource.ics) {
					await trx.updateTable("CalDavEntry").set(values).where("calDavEntryId", "=", existing.calDavEntryId).execute();
				}
			}

			// Everything that was not generated again is gone (or was moved to another calendar)
			const removedIds = [...existingEntries.values()].filter(row => !row.deleted).map(row => row.calDavEntryId);
			if(removedIds.length) {
				await trx
					.updateTable("CalDavEntry")
					.set({ ics: "", deleted: true, syncDate: now, rangeStart: null, rangeEnd: null })
					.where("calDavEntryId", "in", removedIds)
					.execute();
			}

			await this.pruneTombstones(trx, userId, [...projects.keys()]);
		});
	}

	/**
	 * Removes tombstones that all CalDAV sessions of [userId] have already synced past, and all tombstones (and sync states) of calendars
	 * that do not exist anymore
	 *
	 * @param projectSyncIdHashes All projects of [userId]
	 */
	private async pruneTombstones(db: Kysely<KyselyDatabase>, userId: number, projectSyncIdHashes: string[]): Promise<void> {
		const calDavSessions = db
			.selectFrom("Session")
			.select("sessionId")
			.where("userId", "=", userId)
			.where("calDav", "=", true);
		// Sessions that never synced a calendar get all of its entries with their first sync-collection report and need no tombstones
		await db
			.deleteFrom("CalDavEntry")
			.where("userId", "=", userId)
			.where("deleted", "=", true)
			.where(eb => eb.or([
				projectSyncIdHashes.length ? eb("calendarId", "not in", projectSyncIdHashes) : sql<boolean>`1`,
				eb.not(eb.exists(eb
					.selectFrom("CalDavSyncState")
					.select("CalDavSyncState.calDavSyncStateId")
					.where("CalDavSyncState.sessionId", "in", calDavSessions)
					.whereRef("CalDavSyncState.calendarId", "=", "CalDavEntry.calendarId")
					.whereRef("CalDavSyncState.lastSync", "<", "CalDavEntry.syncDate"))),
			]))
			.execute();
		await db
			.deleteFrom("CalDavSyncState")
			.where("sessionId", "in", calDavSessions)
			.$if(projectSyncIdHashes.length > 0, qb => qb.where("calendarId", "not in", projectSyncIdHashes))
			.execute();
	}
}
