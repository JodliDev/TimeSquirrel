import { Inject, Injectable, Logger } from "@nestjs/common";
import { Kysely } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { buildResourceEvents, getResourceDays, overlapsRange, StoredTimeblock } from "./timeblock-ical";
import { PROJECTS_TABLE, ProjectPayload, TIMEBLOCKS_TABLE, TimeblockPayload } from "./timeblock";

/**
 * A project of a user, which is a calendar
 */
export interface CalDavCalendar {
	projectIdHash: string;
	name: string;
	// ARGB value
	color: number;
}

/**
 * A calendar object resource: A timeblock together with its overrides of the same project
 */
export interface CalDavResource {
	// syncIdHash of the timeblock
	resourceId: string;
	// Newest syncDate of the timeblock and its overrides
	syncDate: number;
	// The VEVENTs of the resource (only if requested)
	events?: string;
}

/**
 * Changes of a calendar since a sync token
 */
export interface CalDavChanges {
	changed: CalDavResource[];
	// resourceIds of resources that were removed from the calendar (they may also have never existed in the calendar)
	deleted: string[];
}

interface TimeblockRow {
	syncIdHash: string;
	overrideFor: string | null;
	projectIdHash: string | null;
	syncDate: number;
	// Project of the timeblock that is overridden (if it exists)
	parentProjectIdHash: string | null;
}

interface FullTimeblockRow extends TimeblockRow {
	ics: string | null;
	payload: string;
}

/**
 * An override is part of the resource of the timeblock it overrides, if both have the same project.
 * Otherwise, it is a resource of its own (and the overridden timeblock has an exception date on its day, see the client)
 */
function isAttachedOverride(row: TimeblockRow): boolean {
	return !!row.overrideFor && row.parentProjectIdHash !== null && row.parentProjectIdHash === row.projectIdHash;
}

/**
 * Loads the calendars (projects) and calendar object resources (timeblocks) of the CalDAV endpoint from the SyncEntry table.
 * Every timeblock has its own VEVENT in `SyncEntry.ics`. They are combined into resources when loaded (see {@link buildResourceEvents}).
 */
@Injectable()
export class CalDavService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	private readonly logger = new Logger(CalDavService.name);

	constructor(db: Kysely<KyselyDatabase>) {
		this.db = db;
	}

	async getCalendars(userId: number): Promise<CalDavCalendar[]> {
		const rows = await this.db
			.selectFrom("SyncEntry")
			.select("payload")
			.where("userId", "=", userId)
			.where("tableName", "=", PROJECTS_TABLE)
			.orderBy("syncId")
			.execute();
		return rows.map(row => {
			const { syncIdHash, name, color } = JSON.parse(row.payload) as ProjectPayload;
			return { projectIdHash: syncIdHash, name, color };
		});
	}

	/**
	 * Returns the resources in the calendar of [calendar].
	 *
	 * @param resourceIds Only returns these resources if set
	 * @param fullData If true, the VEVENTs of the resources are built
	 * @param range Only returns resources with occurrences on these days (YYYY-MM-DD, null means unbounded)
	 */
	async getResources(
		userId: number,
		calendar: CalDavCalendar,
		{ resourceIds, fullData, range }: { resourceIds?: string[]; fullData?: boolean; range?: { start: string | null; end: string | null } } = {},
	): Promise<CalDavResource[]> {
		if(resourceIds && !resourceIds.length) {
			return [];
		}
		const rows: FullTimeblockRow[] = await this.selectTimeblockRows(userId)
			.select(["entry.ics", "entry.payload"])
			.where("entry.projectIdHash", "=", calendar.projectIdHash)
			.$if(!!resourceIds, qb => qb.where(eb => eb.or([
				eb("entry.syncIdHash", "in", resourceIds!),
				eb("entry.overrideFor", "in", resourceIds!),
			])))
			.execute();

		const timeblocks: FullTimeblockRow[] = [];
		const overrides = new Map<string, FullTimeblockRow[]>();
		for(const row of rows) {
			if(isAttachedOverride(row)) {
				const list = overrides.get(row.overrideFor!) ?? [];
				list.push(row);
				overrides.set(row.overrideFor!, list);
			}
			else if(!resourceIds || resourceIds.includes(row.syncIdHash)) {
				timeblocks.push(row);
			}
		}

		const resources: CalDavResource[] = [];
		for(const timeblock of timeblocks) {
			const timeblockOverrides = overrides.get(timeblock.syncIdHash) ?? [];
			try {
				const payload = JSON.parse(timeblock.payload) as TimeblockPayload;
				const overridePayloads = timeblockOverrides.map(override => JSON.parse(override.payload) as TimeblockPayload);
				if(range && !overlapsRange(getResourceDays(payload, overridePayloads), range.start, range.end)) {
					continue;
				}
				const toStored = (row: FullTimeblockRow, rowPayload: TimeblockPayload): StoredTimeblock => ({ payload: rowPayload, ics: row.ics });
				resources.push({
					resourceId: timeblock.syncIdHash,
					syncDate: Math.max(timeblock.syncDate, ...timeblockOverrides.map(override => override.syncDate)),
					events: fullData
						? buildResourceEvents(
							toStored(timeblock, payload),
							timeblockOverrides.map((override, index) => toStored(override, overridePayloads[index])),
							calendar.name,
						)
						: undefined,
				});
			}
			catch(error) {
				this.logger.warn(`Skipping timeblock ${timeblock.syncIdHash} of user ${userId}, it could not be converted: ${error}`);
			}
		}
		return resources;
	}

	/**
	 * Returns the resources of [calendar] that changed or were removed since [since] (a sync token).
	 * A resource changes if its timeblock or one of its overrides changes. It is removed if its timeblock is deleted,
	 * moved to another project or becomes an override of a timeblock of the same project.
	 */
	async getChanges(userId: number, calendar: CalDavCalendar, since: number, fullData: boolean): Promise<CalDavChanges> {
		// Timeblocks that changed, and overrides of timeblocks that changed (they may now be attached to or detached from that timeblock)
		const rows = await this.selectTimeblockRows(userId)
			.where(eb => eb.or([
				eb("entry.syncDate", ">=", since),
				eb("parent.syncDate", ">=", since),
			]))
			.execute();

		const changed = new Set<string>();
		const deleted = new Set<string>();
		for(const row of rows) {
			if(row.projectIdHash === calendar.projectIdHash) {
				if(isAttachedOverride(row)) {
					changed.add(row.overrideFor!);
					// It might have been a resource of its own before
					deleted.add(row.syncIdHash);
				}
				else {
					changed.add(row.syncIdHash);
				}
			}
			else {
				// It might have been in this calendar before
				deleted.add(row.syncIdHash);
			}
		}

		const deletions = await this.db
			.selectFrom("Deletion")
			.select("syncIdHash")
			.where("userId", "=", userId)
			.where("tableName", "=", TIMEBLOCKS_TABLE)
			.where("projectIdHash", "=", calendar.projectIdHash)
			.where("syncDate", ">=", since)
			.execute();
		deletions.forEach(deletion => deleted.add(deletion.syncIdHash));

		const changedResources = await this.getResources(userId, calendar, { resourceIds: [...changed], fullData });
		// Resources that exist in this calendar are never reported as deleted
		changedResources.forEach(resource => deleted.delete(resource.resourceId));
		return { changed: changedResources, deleted: [...deleted] };
	}

	/**
	 * Selects the timeblocks of [userId] together with the project of the timeblock they override
	 */
	private selectTimeblockRows(userId: number) {
		return this.db
			.selectFrom("SyncEntry as entry")
			.leftJoin("SyncEntry as parent", join => join
				.onRef("parent.userId", "=", "entry.userId")
				.onRef("parent.syncIdHash", "=", "entry.overrideFor")
				.on("parent.tableName", "=", TIMEBLOCKS_TABLE))
			.select([
				"entry.syncIdHash",
				"entry.overrideFor",
				"entry.projectIdHash",
				"entry.syncDate",
				"parent.projectIdHash as parentProjectIdHash",
			])
			.where("entry.userId", "=", userId)
			.where("entry.tableName", "=", TIMEBLOCKS_TABLE);
	}
}
