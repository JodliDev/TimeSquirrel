import { Inject, Injectable, Logger, OnModuleInit } from "@nestjs/common";
import { ExpressionBuilder, Kysely, Selectable, sql } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { SyncEntry } from "../database/tables/SyncEntry";
import { PROJECTS_TABLE, TIMEBLOCKS_TABLE } from "../sync-tables";
import { CalendarProject } from "./project";
import { TimeblockPayload } from "./timeblock";
import { buildEvents } from "./timeblock-ical";
import { CalDavSourceService } from "./caldav-source.service";

// Tombstones are kept this long, so calendar apps that sync at least this often never miss a deletion
export const TOMBSTONE_RETENTION = 60 * 24 * 60 * 60 * 1000;

// Floating times are displayed in the local time of the calendar app, which can be up to 14 hours away from UTC
const FLOATING_TIME_MARGIN = 14 * 60 * 60 * 1000;

/**
 * The columns of a SyncEntry row before it was changed
 */
export type PreviousSyncEntry = Pick<Selectable<SyncEntry>, "syncIdHash" | "projectId" | "overrideFor" | "calDavResourceId">;

/**
 * A calendar object resource in a calendar
 */
interface ResourceKey {
	calendarId: string;
	resourceId: string;
}

function toKeyString(key: ResourceKey): string {
	return JSON.stringify([key.calendarId, key.resourceId]);
}

function getResourceKey(row: Pick<Selectable<SyncEntry>, "projectId" | "calDavResourceId">): ResourceKey | null {
	return row.projectId !== null && row.calDavResourceId !== null ? { calendarId: row.projectId, resourceId: row.calDavResourceId } : null;
}

/**
 * Collects which timeblocks are affected by a sync
 */
export class CalDavChangeSet {
	// Timeblocks (with their overrides) that have to be regenerated
	readonly groupSyncIdHashes = new Set<string>();
	// Changed and deleted projects
	readonly projectSyncIdHashes = new Set<string>();
	// The resources that changed and deleted timeblocks were part of before the sync, keyed by syncIdHash
	readonly previousResources = new Map<string, ResourceKey | null>();

	/**
	 * Adds the new [payload] of an entry of [tableName], whose row was [previous] before the sync (undefined for new entries)
	 */
	add(tableName: string, payload: { syncIdHash: string; overrideFor?: string | null }, previous?: PreviousSyncEntry): void {
		if(tableName === TIMEBLOCKS_TABLE) {
			this.groupSyncIdHashes.add(payload.overrideFor || payload.syncIdHash);
		}
		this.addPrevious(tableName, payload.syncIdHash, previous);
	}

	/**
	 * Adds the deleted entry [syncIdHash] of [tableName], whose row was [previous] (undefined if it did not exist)
	 */
	addDeletion(tableName: string, syncIdHash: string, previous?: PreviousSyncEntry): void {
		if(tableName === TIMEBLOCKS_TABLE) {
			this.groupSyncIdHashes.add(syncIdHash);
		}
		this.addPrevious(tableName, syncIdHash, previous);
	}

	get isEmpty(): boolean {
		return this.groupSyncIdHashes.size === 0 && this.projectSyncIdHashes.size === 0;
	}

	private addPrevious(tableName: string, syncIdHash: string, previous?: PreviousSyncEntry): void {
		if(tableName === PROJECTS_TABLE) {
			this.projectSyncIdHashes.add(syncIdHash);
		}
		else if(tableName === TIMEBLOCKS_TABLE && previous) {
			this.groupSyncIdHashes.add(previous.overrideFor || previous.syncIdHash);
			// An entry can change multiple times during a sync. Only its state before the sync matters
			if(!this.previousResources.has(previous.syncIdHash)) {
				this.previousResources.set(previous.syncIdHash, getResourceKey(previous));
			}
		}
	}
}

/**
 * A calendar object resource (all VEVENTs of the timeblocks with the same `calDavResourceId`) or the tombstone of one
 */
export interface CalDavResourceInfo {
	resourceId: string;
	// Newest calDavSyncDate of its VEVENTs, or the date of the tombstone
	syncDate: number;
	deleted: boolean;
	// The VEVENTs, only if requested
	events?: string[];
}

/**
 * A project and the current sync token of its calendar
 */
export interface ProjectCalendar extends CalendarProject {
	syncToken: number;
}

/**
 * Generates the CalDAV columns of timeblocks in `SyncEntry` (see there) and answers queries about calendar object resources.
 * Every project is a calendar, its resources are the VEVENTs of the timeblocks of the project, grouped by `calDavResourceId`.
 * Resources that are removed from a calendar are kept as `CalDavTombstone`, so sync-collection reports can return them.
 */
@Injectable()
export class CalDavService implements OnModuleInit {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	@Inject(CalDavSourceService)
	private readonly source: CalDavSourceService;

	constructor(db: Kysely<KyselyDatabase>, source: CalDavSourceService) {
		this.db = db;
		this.source = source;
	}

	/**
	 * Generates the CalDAV columns of timeblocks that were never generated (e.g. after a database migration)
	 */
	async onModuleInit(): Promise<void> {
		const users = await this.db
			.selectFrom("SyncEntry")
			.select("userId")
			.distinct()
			.where("tableName", "=", TIMEBLOCKS_TABLE)
			.where("calDavSyncDate", "is", null)
			.execute();
		for(const { userId } of users) {
			Logger.log(`Generating CalDAV events of user ${userId}`);
			await this.db.transaction().execute(trx => this.regenerate(trx, userId));
		}
	}

	/**
	 * Regenerates the timeblocks that are affected by [changes]. Has to be called after the changes were stored, with the same [db]
	 */
	async applyChanges(db: Kysely<KyselyDatabase>, userId: number, changes: CalDavChangeSet): Promise<void> {
		if(changes.isEmpty) {
			return;
		}
		const groupSyncIdHashes = new Set(changes.groupSyncIdHashes);
		// Everything in the calendars of changed projects (e.g. the summary of events without description is the project name)
		(await this.source.getGroupsOfProjects(userId, [...changes.projectSyncIdHashes], db)).forEach(syncIdHash => groupSyncIdHashes.add(syncIdHash));
		await this.regenerate(db, userId, [...groupSyncIdHashes], changes.previousResources);
	}

	/**
	 * Returns the projects of [userId] (or only the one with [projectSyncIdHash]) with the sync tokens of their calendars
	 * (the newest syncDate of their resources and tombstones)
	 */
	async getCalendars(userId: number, projectSyncIdHash?: string): Promise<ProjectCalendar[]> {
		const projects = await this.source.getProjects(userId, projectSyncIdHash !== undefined ? [projectSyncIdHash] : undefined);
		if(!projects.length) {
			return [];
		}
		const calendarIds = projects.map(project => project.syncIdHash);
		const resourceTokens = await this.db
			.selectFrom("SyncEntry")
			.select(eb => ["projectId as calendarId", eb.fn.max("calDavSyncDate").as("syncToken")])
			.where("userId", "=", userId)
			.where("ics", "is not", null)
			.where("projectId", "in", calendarIds)
			.groupBy("projectId")
			.execute();
		const tombstoneTokens = await this.db
			.selectFrom("CalDavTombstone")
			.select(eb => ["calendarId", eb.fn.max("syncDate").as("syncToken")])
			.where("userId", "=", userId)
			.where("calendarId", "in", calendarIds)
			.groupBy("calendarId")
			.execute();
		const syncTokens = new Map<string, number>();
		for(const row of [...resourceTokens, ...tombstoneTokens]) {
			syncTokens.set(row.calendarId!, Math.max(syncTokens.get(row.calendarId!) ?? 0, Number(row.syncToken ?? 0)));
		}
		return projects
			.map(project => ({ ...project, syncToken: syncTokens.get(project.syncIdHash) ?? 0 }))
			.sort((a, b) => a.name.localeCompare(b.name));
	}

	/**
	 * Returns all resources in the calendar [calendarId] of [userId].
	 * When [range] is set, only resources that can have occurrences inside it are returned.
	 */
	async getResources(userId: number, calendarId: string, withEvents: boolean, range?: { start?: number; end?: number }): Promise<CalDavResourceInfo[]> {
		return this.selectResources(userId, calendarId, withEvents, eb => {
			const conditions = [];
			if(range?.start != null) {
				const start = range.start - FLOATING_TIME_MARGIN;
				conditions.push(eb.or([eb("rangeEnd", "is", null), eb("rangeEnd", ">", start)]));
			}
			if(range?.end != null) {
				conditions.push(eb("rangeStart", "<", range.end + FLOATING_TIME_MARGIN));
			}
			return eb.and(conditions);
		});
	}

	/**
	 * Returns the resource [resourceId] in the calendar [calendarId] of [userId], or its tombstone
	 */
	async getResource(userId: number, calendarId: string, resourceId: string, withEvents: boolean): Promise<CalDavResourceInfo | undefined> {
		const [resource] = await this.selectResources(userId, calendarId, withEvents, eb => eb("calDavResourceId", "=", resourceId));
		if(resource) {
			return resource;
		}
		const tombstone = await this.db
			.selectFrom("CalDavTombstone")
			.select("syncDate")
			.where("userId", "=", userId)
			.where("calendarId", "=", calendarId)
			.where("resourceId", "=", resourceId)
			.executeTakeFirst();
		return tombstone && { resourceId, syncDate: tombstone.syncDate, deleted: true };
	}

	/**
	 * Returns true if the resource [resourceId] exists in any calendar of [userId]
	 */
	async hasResource(userId: number, resourceId: string): Promise<boolean> {
		const row = await this.db
			.selectFrom("SyncEntry")
			.select("syncId")
			.where("userId", "=", userId)
			.where("calDavResourceId", "=", resourceId)
			.executeTakeFirst();
		return !!row;
	}

	/**
	 * Returns all resources and tombstones in the calendar [calendarId] of [userId] that changed after [syncToken]
	 */
	async getChangedResources(userId: number, calendarId: string, syncToken: number, withEvents: boolean): Promise<CalDavResourceInfo[]> {
		const resources = await this.selectResources(userId, calendarId, withEvents, eb => eb("calDavSyncDate", ">", syncToken));
		const tombstones = await this.db
			.selectFrom("CalDavTombstone")
			.select(["resourceId", "syncDate"])
			.where("userId", "=", userId)
			.where("calendarId", "=", calendarId)
			.where("syncDate", ">", syncToken)
			.execute();
		return [...resources, ...tombstones.map(row => ({ ...row, deleted: true }))]
			.sort((a, b) => a.resourceId.localeCompare(b.resourceId));
	}

	/**
	 * Returns true if all changes after [syncToken] can still be returned for a calendar whose current sync token is [calendarSyncToken].
	 * Tombstones are only kept for {@link TOMBSTONE_RETENTION}, so older tokens are only valid if nothing changed since.
	 */
	isSyncTokenValid(syncToken: number, calendarSyncToken: number): boolean {
		return syncToken >= Date.now() - TOMBSTONE_RETENTION || syncToken >= calendarSyncToken;
	}

	/**
	 * Returns the resources in the calendar [calendarId] of [userId] that have at least one VEVENT matching [filter].
	 * The VEVENTs of a resource start with the one of its timeblock
	 */
	private async selectResources(
		userId: number,
		calendarId: string,
		withEvents: boolean,
		filter: (eb: ExpressionBuilder<KyselyDatabase, "SyncEntry">) => ReturnType<ExpressionBuilder<KyselyDatabase, "SyncEntry">["and"]>,
	): Promise<CalDavResourceInfo[]> {
		const selectEvents = () => this.db
			.selectFrom("SyncEntry")
			.where("userId", "=", userId)
			.where("projectId", "=", calendarId)
			.where("ics", "is not", null);
		const rows = await selectEvents()
			.select(["calDavResourceId", "calDavSyncDate", "ics"])
			.where("calDavResourceId", "in", selectEvents().select("calDavResourceId").where(filter))
			.orderBy("calDavResourceId")
			.orderBy(sql`syncIdHash != calDavResourceId`)
			.orderBy("rangeStart")
			.execute();

		const resources = new Map<string, CalDavResourceInfo>();
		for(const row of rows) {
			const resource = resources.get(row.calDavResourceId!)
				?? { resourceId: row.calDavResourceId!, syncDate: 0, deleted: false, events: withEvents ? [] : undefined };
			resource.syncDate = Math.max(resource.syncDate, row.calDavSyncDate ?? 0);
			resource.events?.push(row.ics!);
			resources.set(resource.resourceId, resource);
		}
		return [...resources.values()];
	}

	/**
	 * Regenerates the CalDAV columns of the given groups (timeblocks with their overrides, all timeblocks if undefined) of [userId].
	 * All VEVENTs of a resource that changed get a new calDavSyncDate. Resources that are removed from a calendar get a tombstone.
	 *
	 * @param previousResources The resources of changed and deleted timeblocks before the change (see {@link CalDavChangeSet})
	 */
	private async regenerate(
		db: Kysely<KyselyDatabase>,
		userId: number,
		groupSyncIdHashes?: string[],
		previousResources = new Map<string, ResourceKey | null>(),
	): Promise<void> {
		const now = Date.now();
		const rows = !groupSyncIdHashes || groupSyncIdHashes.length
			? await this.source.selectTimeblocks(userId, groupSyncIdHashes, db)
				.select(["syncId", "syncIdHash", "payload", "projectId", "ics", "calDavResourceId", "calDavSyncDate", "rangeStart", "rangeEnd"])
				.execute()
			: [];
		const projects = await this.source.getProjects(userId, undefined, db);
		const events = buildEvents(rows.map(row => JSON.parse(row.payload) as TimeblockPayload), new Map(projects.map(project => [project.syncIdHash, project])));

		// Resources whose VEVENTs changed, before and after the change
		const touched = new Map<string, ResourceKey>();
		const touch = (key: ResourceKey | null) => key && touched.set(toKeyString(key), key);
		const remaining = new Set<string>();
		const rowSyncIdHashes = new Set(rows.map(row => row.syncIdHash));
		// Deleted timeblocks
		previousResources.forEach((key, syncIdHash) => !rowSyncIdHashes.has(syncIdHash) && touch(key));
		rows.forEach((row, index) => {
			const event = events[index];
			const previousKey = previousResources.has(row.syncIdHash) ? previousResources.get(row.syncIdHash)! : getResourceKey(row);
			const key = getResourceKey({ projectId: row.projectId, calDavResourceId: event.resourceId });
			if(key) {
				remaining.add(toKeyString(key));
			}
			if(row.ics !== event.ics || (previousKey && toKeyString(previousKey)) !== (key && toKeyString(key))) {
				touch(previousKey);
				touch(key);
			}
		});

		for(const [index, row] of rows.entries()) {
			const event = events[index];
			const key = getResourceKey({ projectId: row.projectId, calDavResourceId: event.resourceId });
			const isTouched = !!key && touched.has(toKeyString(key));
			const isChanged = row.ics !== event.ics
				|| row.calDavResourceId !== event.resourceId
				|| row.rangeStart !== event.rangeStart
				|| row.rangeEnd !== event.rangeEnd;
			if(isTouched || isChanged || row.calDavSyncDate === null) {
				await db
					.updateTable("SyncEntry")
					.set({
						ics: event.ics,
						calDavResourceId: event.resourceId,
						calDavSyncDate: isTouched || row.calDavSyncDate === null ? now : row.calDavSyncDate,
						rangeStart: event.rangeStart,
						rangeEnd: event.rangeEnd,
					})
					.where("syncId", "=", row.syncId)
					.execute();
			}
		}

		for(const [keyString, key] of touched) {
			if(remaining.has(keyString)) {
				await db
					.deleteFrom("CalDavTombstone")
					.where("userId", "=", userId)
					.where("calendarId", "=", key.calendarId)
					.where("resourceId", "=", key.resourceId)
					.execute();
			}
			else {
				await db
					.insertInto("CalDavTombstone")
					.values({ userId, ...key, syncDate: now })
					.onConflict(oc => oc.columns(["userId", "calendarId", "resourceId"]).doUpdateSet({ syncDate: now }))
					.execute();
			}
		}

		await this.pruneTombstones(db, userId, projects.map(project => project.syncIdHash));
	}

	/**
	 * Removes tombstones that are older than {@link TOMBSTONE_RETENTION}, and all tombstones of calendars that do not exist anymore
	 *
	 * @param projectSyncIdHashes All projects of [userId]
	 */
	private async pruneTombstones(db: Kysely<KyselyDatabase>, userId: number, projectSyncIdHashes: string[]): Promise<void> {
		await db
			.deleteFrom("CalDavTombstone")
			.where("userId", "=", userId)
			.where(eb => eb.or([
				eb("syncDate", "<", Date.now() - TOMBSTONE_RETENTION),
				projectSyncIdHashes.length ? eb("calendarId", "not in", projectSyncIdHashes) : sql<boolean>`1`,
			]))
			.execute();
	}
}
