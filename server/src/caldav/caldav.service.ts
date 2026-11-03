import { Inject, Injectable } from "@nestjs/common";
import { Kysely, Selectable, sql } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { CalDavEntry } from "../database/tables/CalDavEntry";
import { Project } from "../database/tables/Project";
import { PROJECTS_TABLE, TIMEBLOCKS_TABLE } from "../sync-tables";
import { CalendarProject, ProjectPayload } from "./project";
import { buildCalendarResources } from "./timeblock-ical";
import { CalDavSourceService } from "./caldav-source.service";

// Tombstones are kept this long, so calendar apps that sync at least this often never miss a deletion
export const TOMBSTONE_RETENTION = 60 * 24 * 60 * 60 * 1000;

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

/**
 * Maintains the pre-rendered CalDavEntry rows (one per calendar object resource) and answers queries about them
 */
@Injectable()
export class CalDavService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	@Inject(CalDavSourceService)
	private readonly source: CalDavSourceService;

	constructor(db: Kysely<KyselyDatabase>, source: CalDavSourceService) {
		this.db = db;
		this.source = source;
	}

	/**
	 * Updates the project cache and rebuilds the CalDavEntry rows that are affected by [changes].
	 * Users that never used CalDAV have no entries. They are created on their first CalDAV request (see {@link ensureEntries}).
	 */
	async applyChanges(userId: number, changes: CalDavChangeSet): Promise<void> {
		if(changes.isEmpty) {
			return;
		}
		await this.db.transaction().execute(async trx => {
			for(const [syncIdHash, project] of changes.projects) {
				await trx.deleteFrom("Project").where("userId", "=", userId).where("syncIdHash", "=", syncIdHash).execute();
				if(project) {
					await trx.insertInto("Project").values(this.toProjectRow(userId, project)).execute();
				}
			}
		});
		if(!(await this.hasEntries(userId))) {
			return;
		}

		const groupSyncIdHashes = new Set(changes.groupSyncIdHashes);
		const projectSyncIdHashes = [...changes.projects.keys()];
		if(projectSyncIdHashes.length) {
			// Everything that is (or was) shown in the calendars of the changed projects
			(await this.source.getGroupsOfProjects(userId, projectSyncIdHashes)).forEach(syncIdHash => groupSyncIdHashes.add(syncIdHash));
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
	}

	/**
	 * Creates the CalDavEntry rows of [userId] if there are none (on the first CalDAV request). Afterwards they are kept up to date
	 * by {@link applyChanges}
	 */
	async ensureEntries(userId: number): Promise<void> {
		if(!(await this.hasEntries(userId))) {
			await this.rebuild(userId);
		}
	}

	/**
	 * Returns the projects of [userId] (or only the one with [projectSyncIdHash]) with the sync tokens of their calendars
	 * (the newest syncDate of their entries)
	 */
	async getCalendars(userId: number, projectSyncIdHash?: string): Promise<ProjectCalendar[]> {
		const projects = await this.source.getProjects(userId, projectSyncIdHash !== undefined ? [projectSyncIdHash] : undefined);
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
	 * Returns true if the resource [syncIdHash] exists (and is no tombstone) in any calendar of [userId]
	 */
	async hasEntryInAnyCalendar(userId: number, syncIdHash: string): Promise<boolean> {
		const row = await this.db
			.selectFrom("CalDavEntry")
			.select("calDavEntryId")
			.where("userId", "=", userId)
			.where("syncIdHash", "=", syncIdHash)
			.where("deleted", "=", false)
			.executeTakeFirst();
		return !!row;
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
	 * Returns true if all changes after [syncToken] can still be returned for a calendar whose current sync token is [calendarSyncToken].
	 * Tombstones are only kept for {@link TOMBSTONE_RETENTION}, so older tokens are only valid if nothing changed since.
	 */
	isSyncTokenValid(syncToken: number, calendarSyncToken: number): boolean {
		return syncToken >= Date.now() - TOMBSTONE_RETENTION || syncToken >= calendarSyncToken;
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
	 * Regenerates the CalDavEntry rows of the given groups (all timeblocks if [groupSyncIdHashes] is undefined).
	 * Rows whose content did not change keep their syncDate. Rows that are not generated anymore become tombstones.
	 */
	private async rebuild(userId: number, groupSyncIdHashes?: string[]): Promise<void> {
		if(groupSyncIdHashes && !groupSyncIdHashes.length) {
			return;
		}
		const now = Date.now();
		const timeblocks = await this.source.getTimeblocks(userId, groupSyncIdHashes);
		const projects = new Map((await this.source.getProjects(userId)).map(project => [project.syncIdHash, project]));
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
						.onConflict(oc => oc.columns(["userId", "calendarId", "syncIdHash"]).doUpdateSet(values))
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
	 * Removes tombstones that are older than {@link TOMBSTONE_RETENTION}, and all tombstones of calendars that do not exist anymore
	 *
	 * @param projectSyncIdHashes All projects of [userId]
	 */
	private async pruneTombstones(db: Kysely<KyselyDatabase>, userId: number, projectSyncIdHashes: string[]): Promise<void> {
		await db
			.deleteFrom("CalDavEntry")
			.where("userId", "=", userId)
			.where("deleted", "=", true)
			.where(eb => eb.or([
				eb("syncDate", "<", Date.now() - TOMBSTONE_RETENTION),
				projectSyncIdHashes.length ? eb("calendarId", "not in", projectSyncIdHashes) : sql<boolean>`1`,
			]))
			.execute();
	}
}
