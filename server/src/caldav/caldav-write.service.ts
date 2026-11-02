import { createHash, randomUUID } from "node:crypto";
import { Inject, Injectable } from "@nestjs/common";
import { Kysely } from "kysely";
import { DateTime } from "luxon";
import { KyselyDatabase } from "../database/definitions";
import { PROJECTS_TABLE, TIMEBLOCKS_TABLE } from "../sync-tables";
import { SyncPayload, SyncService } from "../sync.service";
import { CalDavError } from "./caldav-error";
import { CalDavService } from "./caldav.service";
import { CalendarProject, parseHexColor, ProjectPayload } from "./project";
import { daysBetween, getEventTimes, groupOverrides, RECURRENCE_NONE, TimeblockPayload, toDateValue, toTimeValue } from "./timeblock";
import { ParsedEvent, ParsedResource, parseCalendarResource } from "./timeblock-ical-parser";

// brandOrange of the client
const DEFAULT_PROJECT_COLOR = 0xFFE8742B;
const DEFAULT_PROJECT_NAME = "Calendar";

type TimeblockFields = Pick<TimeblockPayload, "description" | "date" | "startTime" | "endTime" | "projectId">;

function createSyncIdHash(): string {
	return createHash("sha256").update(randomUUID()).digest("hex");
}

function notFound(): never {
	throw new CalDavError(404, "Not found");
}

/**
 * Collects the timeblocks and projects that are changed by a CalDAV request
 */
class TimeblockChanges {
	readonly timeblocks = new Map<string, TimeblockPayload>();
	readonly projects = new Map<string, ProjectPayload>();
	readonly deletions = new Set<string>();
	readonly projectDeletions = new Set<string>();
	// Projects in [projects] that already exist
	readonly existingProjects = new Set<string>();
	// The affected timeblocks before the request, keyed by syncIdHash
	readonly existing: Map<string, TimeblockPayload>;
	private readonly now: number;

	constructor(existing: TimeblockPayload[], now: number) {
		this.existing = new Map(existing.map(entry => [entry.syncIdHash, entry]));
		this.now = now;
	}

	save(entry: TimeblockPayload): void {
		const old = this.existing.get(entry.syncIdHash);
		this.deletions.delete(entry.syncIdHash);
		if(old && isSameTimeblock(old, entry)) {
			this.timeblocks.delete(entry.syncIdHash);
			return;
		}
		// Updates are only stored when they are newer than the existing entry
		this.timeblocks.set(entry.syncIdHash, { ...entry, lastChange: Math.max(this.now, (old?.lastChange ?? 0) + 1) });
	}

	delete(syncIdHash: string): void {
		this.timeblocks.delete(syncIdHash);
		if(this.existing.has(syncIdHash)) {
			this.deletions.add(syncIdHash);
		}
	}
}

/**
 * Returns the fields of a timeblock in [project] (the calendar it was written to) for [event].
 * The summary is the description, unless it is the name of the project (which is used as summary of events without description).
 */
function getFields(event: ParsedEvent, project: CalendarProject): TimeblockFields {
	const start = event.start.startOf("minute");
	const day = start.startOf("day");
	let end = event.end.startOf("minute");
	// The client can not store midnight of the next day as end time
	if(+end === +day.plus({ days: 1 })) {
		end = end.minus({ minutes: 1 });
	}
	if(end <= start) {
		throw new CalDavError(403, "Events have to end after they start");
	}
	if(!end.hasSame(start, "day")) {
		throw new CalDavError(403, "Events have to start and end on the same day");
	}
	return {
		projectId: project.syncIdHash,
		description: event.summary === project.name ? "" : event.summary,
		date: toDateValue(day),
		startTime: toTimeValue(start),
		endTime: toTimeValue(end),
	};
}

/**
 * Returns an override of [parent] for the occurrence on [date].
 * Deletion overrides are copies of the timeblock on the day of the occurrence, like in the client.
 */
function createOverride(parent: TimeblockPayload, date: string, isDeletion: boolean, existing?: TimeblockPayload): TimeblockPayload {
	return {
		...parent,
		id: existing?.id ?? 0,
		syncIdHash: existing?.syncIdHash ?? createSyncIdHash(),
		date,
		recurrence: RECURRENCE_NONE,
		endRecurrence: null,
		overrideFor: parent.syncIdHash,
		overrideDeletion: isDeletion,
	};
}

function isSameTimeblock(a: TimeblockPayload, b: TimeblockPayload): boolean {
	return (a.description ?? "") === (b.description ?? "")
		&& a.date === b.date
		&& a.startTime === b.startTime
		&& a.endTime === b.endTime
		&& a.recurrence === b.recurrence
		&& (a.endRecurrence ?? null) === (b.endRecurrence ?? null)
		&& a.projectId === b.projectId
		&& (a.overrideFor ?? null) === (b.overrideFor ?? null)
		&& !!a.overrideDeletion === !!b.overrideDeletion;
}

/**
 * Stores changes of CalDAV clients as timeblocks and projects.
 * Changes are stored like changes of a device (see {@link SyncService.applyChanges}), so they are synced to all devices.
 *
 * Mapping (the reverse of `buildCalendarResources()`):
 * - Every calendar is a project. Events get the project of the calendar they are written to
 * - The event (with RRULE) is the timeblock. Only daily and weekly recurrences are supported
 * - EXDATE and cancelled exceptions become deletion overrides, other exceptions (RECURRENCE-ID) become overrides.
 *   All of them are part of the resource of their timeblock (the resource name is the syncIdHash of the timeblock).
 *   Like in the client, exceptions can not move an occurrence to another day
 * - Overrides of another project than their timeblock are separate resources (named by the syncIdHash of the override)
 *   in the calendar of their project. Deleting them deletes their occurrence
 */
@Injectable()
export class CalDavWriteService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	@Inject(CalDavService)
	private readonly calDavService: CalDavService;

	@Inject(SyncService)
	private readonly syncService: SyncService;

	constructor(db: Kysely<KyselyDatabase>, calDavService: CalDavService, syncService: SyncService) {
		this.db = db;
		this.calDavService = calDavService;
		this.syncService = syncService;
	}

	/**
	 * Creates or replaces the calendar object resource [syncIdHash] in the calendar [calendarId] with [ics].
	 * A resource of another calendar with the same name is moved to [calendarId].
	 */
	async putResource(userId: number, calendarId: string, syncIdHash: string, ics: string): Promise<void> {
		const parsed = parseCalendarResource(ics);
		const [project] = await this.calDavService.getProjects(userId, [calendarId]);
		if(!project) {
			notFound();
		}
		const changes = new TimeblockChanges(await this.calDavService.getTimeblocks(userId, [syncIdHash]), Date.now());
		const timeblock = changes.existing.get(syncIdHash);
		if(timeblock?.overrideFor) {
			// Overrides only have their own resource while they are shown in another calendar than their timeblock
			if(!(await this.hasResource(userId, syncIdHash))) {
				throw new CalDavError(409, "The resource name is already used");
			}
			this.putOccurrence(changes, timeblock, project, parsed);
		}
		else if(!timeblock && await this.syncEntryExists(userId, syncIdHash)) {
			throw new CalDavError(409, "The resource name is already used");
		}
		else {
			this.putSeries(changes, syncIdHash, timeblock, project, parsed);
		}
		await this.applyChanges(userId, changes);
	}

	/**
	 * Deletes the calendar object resource [syncIdHash] in the calendar [calendarId].
	 * Timeblocks are deleted with their overrides (like the client does). Overrides with their own resource become deletion overrides.
	 *
	 * @param ifMatch Value of the If-Match header
	 */
	async deleteResource(userId: number, calendarId: string, syncIdHash: string, ifMatch?: string): Promise<void> {
		const entry = await this.calDavService.getEntry(userId, calendarId, syncIdHash, false);
		if(!entry || entry.deleted) {
			notFound();
		}
		if(ifMatch && ifMatch !== "*" && ifMatch.replace(/^(W\/)?"|"$/g, "") !== String(entry.syncDate)) {
			throw new CalDavError(412, "The resource was changed");
		}
		const changes = new TimeblockChanges(await this.calDavService.getTimeblocks(userId, [syncIdHash]), Date.now());
		const timeblock = changes.existing.get(syncIdHash);
		const parent = timeblock?.overrideFor
			? (await this.calDavService.getTimeblocks(userId, [timeblock.overrideFor])).find(candidate => candidate.syncIdHash === timeblock.overrideFor)
			: undefined;
		if(timeblock && parent) {
			changes.save(createOverride(parent, timeblock.date, true, timeblock));
		}
		else {
			changes.existing.forEach((_, key) => changes.delete(key));
		}
		await this.applyChanges(userId, changes);
	}

	/**
	 * Creates a project for the calendar [calendarId] (MKCALENDAR)
	 *
	 * @param color Value of the calendar-color property
	 */
	async createCalendar(userId: number, calendarId: string, name?: string, color?: string): Promise<void> {
		if(await this.syncEntryExists(userId, calendarId)) {
			throw new CalDavError(405, "The calendar already exists");
		}
		const now = Date.now();
		const changes = new TimeblockChanges([], now);
		changes.projects.set(calendarId, {
			id: 0,
			syncIdHash: calendarId,
			lastChange: now,
			name: name?.trim() || DEFAULT_PROJECT_NAME,
			color: parseHexColor(color) ?? DEFAULT_PROJECT_COLOR,
		});
		await this.applyChanges(userId, changes);
	}

	/**
	 * Changes the name and the color of the project of the calendar [calendarId].
	 * Empty names (removed displayname) and colors that are no `#RRGGBB(AA)` value keep the current value.
	 *
	 * @param color Value of the calendar-color property
	 */
	async updateCalendar(userId: number, calendarId: string, name?: string, color?: string): Promise<void> {
		const row = await this.db
			.selectFrom("SyncEntry")
			.select("payload")
			.where("userId", "=", userId)
			.where("tableName", "=", PROJECTS_TABLE)
			.where("syncIdHash", "=", calendarId)
			.executeTakeFirst();
		if(!row) {
			notFound();
		}
		const project = JSON.parse(row.payload) as ProjectPayload;
		const changed: ProjectPayload = {
			...project,
			name: name?.trim() || project.name,
			color: parseHexColor(color) ?? project.color,
		};
		if(changed.name === project.name && changed.color === project.color) {
			return;
		}
		const now = Date.now();
		const changes = new TimeblockChanges([], now);
		// Updates are only stored when they are newer than the existing entry
		changes.projects.set(calendarId, { ...changed, lastChange: Math.max(now, (project.lastChange ?? 0) + 1) });
		changes.existingProjects.add(calendarId);
		await this.applyChanges(userId, changes);
	}

	/**
	 * Deletes the project of the calendar [calendarId] and its timeblocks (with all overrides of them)
	 */
	async deleteCalendar(userId: number, calendarId: string): Promise<void> {
		const [project] = await this.calDavService.getProjects(userId, [calendarId]);
		if(!project) {
			notFound();
		}
		const timeblocks = await this.calDavService.getTimeblocks(userId, await this.calDavService.getGroupsOfProjects(userId, [calendarId]));
		const deletedTimeblocks = new Set(timeblocks.filter(entry => !entry.overrideFor && entry.projectId === calendarId).map(entry => entry.syncIdHash));
		const changes = new TimeblockChanges(timeblocks, Date.now());
		timeblocks
			.filter(entry => entry.projectId === calendarId || deletedTimeblocks.has(entry.overrideFor ?? ""))
			.forEach(entry => changes.delete(entry.syncIdHash));
		changes.projectDeletions.add(calendarId);
		await this.applyChanges(userId, changes);
	}

	/**
	 * Stores [parsed] as the override [override] (a single occurrence that has its own resource)
	 */
	private putOccurrence(changes: TimeblockChanges, override: TimeblockPayload, project: CalendarProject, parsed: ParsedResource): void {
		if(parsed.recurrence || parsed.exceptions.length) {
			throw new CalDavError(403, "Single occurrences of a recurring event can not recur");
		}
		const fields = getFields(parsed.master, project);
		if(fields.date !== override.date) {
			throw new CalDavError(403, "Occurrences can only be moved within their day");
		}
		changes.save({ ...override, ...fields });
	}

	/**
	 * Stores [parsed] as the timeblock [syncIdHash] (which is [timeblock] if it exists) in [project] and its overrides
	 */
	private putSeries(
		changes: TimeblockChanges,
		syncIdHash: string,
		timeblock: TimeblockPayload | undefined,
		project: CalendarProject,
		parsed: ParsedResource,
	): void {
		const parent: TimeblockPayload = {
			...(timeblock ?? { id: 0, syncIdHash, lastChange: 0 }),
			...getFields(parsed.master, project),
			recurrence: parsed.recurrence?.frequency ?? RECURRENCE_NONE,
			endRecurrence: parsed.recurrence?.endRecurrence ? toDateValue(parsed.recurrence.endRecurrence) : null,
			overrideFor: null,
			overrideDeletion: false,
		};
		if(parent.endRecurrence != null && parent.endRecurrence < parent.date) {
			// The first occurrence always exists, so this is a single event
			parent.recurrence = RECURRENCE_NONE;
			parent.endRecurrence = null;
		}
		changes.save(parent);

		// Existing overrides that are part of this resource, keyed by the date of the occurrence they replace
		const existingOverrides = new Map<string, TimeblockPayload[]>();
		if(timeblock) {
			const groups = groupOverrides(timeblock, [...changes.existing.values()].filter(entry => entry.overrideFor === syncIdHash));
			if(groups.isSeries) {
				for(const [day, overrides] of groups.byOccurrence) {
					existingOverrides.set(toDateValue(getEventTimes(timeblock, day).start), overrides);
				}
			}
		}

		// Overrides that the resource asks for, keyed by the date of the occurrence they replace (null for deleted occurrences).
		// Exceptions of days without an occurrence are ignored, like in buildCalendarResources()
		const wantedOverrides = new Map<string, ParsedEvent | null>();
		const { isOccurrence } = groupOverrides(parent, []);
		const firstStart = getEventTimes(parent, 0).start;
		const addWanted = (recurrenceId: DateTime, event: ParsedEvent | null) => {
			if(isOccurrence(daysBetween(firstStart, recurrenceId))) {
				wantedOverrides.set(toDateValue(recurrenceId), event);
			}
		};
		parsed.recurrence?.exDates.forEach(exDate => addWanted(exDate, null));
		parsed.exceptions.forEach(exception => addWanted(exception.recurrenceId, exception.event));

		for(const date of new Set([...existingOverrides.keys(), ...wantedOverrides.keys()])) {
			// Further overrides of the occurrence are leftovers of simultaneous changes (see groupOverrides())
			const [existing, ...leftovers] = existingOverrides.get(date) ?? [];
			leftovers.forEach(entry => changes.delete(entry.syncIdHash));
			const event = wantedOverrides.get(date);
			const hasOwnResource = !!existing && !existing.overrideDeletion && existing.projectId !== timeblock?.projectId;
			if(event === null && hasOwnResource) {
				// The occurrence is shown in the calendar of its project (and excluded here). It is changed through its own resource
				continue;
			}
			if(event === undefined) {
				// Removing an exception brings back the regular occurrence
				changes.delete(existing.syncIdHash);
			}
			else if(event || !existing?.overrideDeletion) {
				const override = createOverride(parent, date, !event, existing);
				changes.save(event ? { ...override, ...getFields(event, project) } : override);
			}
		}
	}

	/**
	 * Returns true if the calendar object resource [syncIdHash] exists in any calendar of [userId]
	 */
	private async hasResource(userId: number, syncIdHash: string): Promise<boolean> {
		const row = await this.db
			.selectFrom("CalDavEntry")
			.select("calDavEntryId")
			.where("userId", "=", userId)
			.where("syncIdHash", "=", syncIdHash)
			.where("deleted", "=", false)
			.executeTakeFirst();
		return !!row;
	}

	private async syncEntryExists(userId: number, syncIdHash: string): Promise<boolean> {
		const row = await this.db
			.selectFrom("SyncEntry")
			.select("syncId")
			.where("userId", "=", userId)
			.where("syncIdHash", "=", syncIdHash)
			.executeTakeFirst();
		return !!row;
	}

	private async applyChanges(userId: number, changes: TimeblockChanges): Promise<void> {
		const now = Date.now();
		const created = [...changes.timeblocks.keys(), ...changes.projects.keys()]
			.filter(syncIdHash => !changes.existing.has(syncIdHash) && !changes.existingProjects.has(syncIdHash));
		if(created.length) {
			// A resource can be created again after it was deleted (e.g. undo in the calendar app). Devices must not delete it afterwards
			await this.db
				.deleteFrom("Deletion")
				.where("userId", "=", userId)
				.where("syncIdHash", "in", created)
				.execute();
		}
		await this.syncService.applyChanges(
			userId,
			{
				[PROJECTS_TABLE]: [...changes.projects.values()] as SyncPayload[],
				[TIMEBLOCKS_TABLE]: [...changes.timeblocks.values()],
			},
			[
				...[...changes.deletions].map(syncIdHash => ({ syncIdHash, table: TIMEBLOCKS_TABLE, deleteDate: now })),
				...[...changes.projectDeletions].map(syncIdHash => ({ syncIdHash, table: PROJECTS_TABLE, deleteDate: now })),
			],
			now,
		);
	}
}
