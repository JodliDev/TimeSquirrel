import { createHash, randomUUID } from "node:crypto";
import { Inject, Injectable } from "@nestjs/common";
import { Kysely } from "kysely";
import { DateTime } from "luxon";
import { KyselyDatabase } from "../database/definitions";
import { SyncPayload, SyncService } from "../sync.service";
import { CalDavService, ProjectPayload, PROJECTS_TABLE, TIMEBLOCKS_TABLE } from "./caldav.service";
import {
	CALENDAR_ZONE,
	CalendarProject,
	getEventTimes,
	groupOverrides,
	OccurrenceOverrides,
	RECURRENCE_NONE,
	TimeblockPayload,
	toDateValue,
	toTimeValue,
} from "./timeblock-ical";
import { calendarDaysBetween, CalDavError, ParsedEvent, ParsedResource, parseCalendarResource } from "./timeblock-ical-parser";

// brandOrange of the client
const DEFAULT_PROJECT_COLOR = 0xFFE8742B;
const DEFAULT_PROJECT_NAME = "Calendar";
const SUMMARY_SEPARATOR = " - ";

type TimeblockFields = Pick<TimeblockPayload, "description" | "date" | "startTime" | "endTime" | "projectId">;

function hash(text: string): string {
	return createHash("sha256").update(text).digest("hex");
}

function createSyncIdHash(): string {
	return hash(randomUUID());
}

/**
 * Collects the timeblocks and projects that are changed by a CalDAV request
 */
class TimeblockChanges {
	readonly timeblocks = new Map<string, TimeblockPayload>();
	readonly projects = new Map<string, ProjectPayload>();
	readonly deletions = new Set<string>();
	// The timeblock and its overrides before the request, keyed by syncIdHash
	readonly existing: Map<string, TimeblockPayload>;
	private readonly now: number;
	private readonly allProjects: Pick<CalendarProject, "syncIdHash" | "name">[];

	constructor(existing: TimeblockPayload[], projects: CalendarProject[], now: number) {
		this.existing = new Map(existing.map(entry => [entry.syncIdHash, entry]));
		this.allProjects = projects;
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

	/**
	 * Returns the fields of a timeblock for [event].
	 * The project is taken from the summary ("Project - description") or the categories. If neither names an existing project,
	 * [fallbackProjectId] is used. Without a fallback, a new project is created.
	 */
	getFields(event: ParsedEvent, fallbackProjectId?: string): TimeblockFields {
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
			...this.resolveProject(event, fallbackProjectId),
			date: toDateValue(day),
			startTime: toTimeValue(start),
			endTime: toTimeValue(end),
		};
	}

	private resolveProject(event: ParsedEvent, fallbackProjectId?: string): Pick<TimeblockPayload, "projectId" | "description"> {
		const { summary, categories } = event;
		const projects = [...this.allProjects, ...this.projects.values()];

		const prefixProject = projects
			.filter(project => summary === project.name || summary.startsWith(project.name + SUMMARY_SEPARATOR))
			.sort((a, b) => b.name.length - a.name.length)[0];
		const project = prefixProject ?? projects.find(project => categories.includes(project.name));
		if(project) {
			return { projectId: project.syncIdHash, description: stripProjectName(summary, project.name) };
		}
		if(fallbackProjectId) {
			return { projectId: fallbackProjectId, description: summary };
		}

		const separatorIndex = summary.indexOf(SUMMARY_SEPARATOR);
		let name: string;
		let description: string;
		if(separatorIndex > 0) {
			name = summary.substring(0, separatorIndex);
			description = summary.substring(separatorIndex + SUMMARY_SEPARATOR.length);
		}
		else if(categories.length) {
			name = categories[0];
			description = summary;
		}
		else {
			name = summary || DEFAULT_PROJECT_NAME;
			description = "";
		}
		const newProject: ProjectPayload = { id: 0, syncIdHash: createSyncIdHash(), lastChange: this.now, name, color: DEFAULT_PROJECT_COLOR };
		this.projects.set(newProject.syncIdHash, newProject);
		return { projectId: newProject.syncIdHash, description };
	}
}

function stripProjectName(summary: string, projectName: string): string {
	if(summary === projectName) {
		return "";
	}
	return summary.startsWith(projectName + SUMMARY_SEPARATOR) ? summary.substring(projectName.length + SUMMARY_SEPARATOR.length) : summary;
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
 * Stores calendar object resources that CalDAV clients send as timeblocks.
 * Changes are stored like changes of a device (see {@link SyncService.applyChanges}), so they are synced to all devices.
 *
 * Mapping (the reverse of `buildCalendarResources()`):
 * - The event (with RRULE) is the timeblock. Only daily and weekly recurrences are supported
 * - EXDATE and cancelled exceptions become deletion overrides, other exceptions (RECURRENCE-ID) become overrides.
 *   All of them are part of the resource of their timeblock (the resource name is the syncIdHash of the timeblock).
 *   Exceptions that move an occurrence to another day become a deletion override and a separate timeblock,
 *   because an override always replaces the occurrence on its own day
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
	 * Creates or replaces the calendar object resource [syncIdHash] with [ics]
	 */
	async putResource(userId: number, syncIdHash: string, ics: string): Promise<void> {
		const parsed = parseCalendarResource(ics);
		const changes = await this.loadChanges(userId, syncIdHash);
		const timeblock = changes.existing.get(syncIdHash);
		// Overrides are part of the resource of their timeblock
		if(timeblock?.overrideFor || (!timeblock && await this.syncEntryExists(userId, syncIdHash))) {
			throw new CalDavError(409, "The resource name is already used");
		}
		this.putSeries(changes, syncIdHash, timeblock, parsed);
		await this.applyChanges(userId, changes);
	}

	/**
	 * Deletes the calendar object resource [syncIdHash] (the timeblock and its overrides, like the client does)
	 *
	 * @param ifMatch Value of the If-Match header
	 */
	async deleteResource(userId: number, syncIdHash: string, ifMatch?: string): Promise<void> {
		const [entry] = await this.calDavService.getEntriesBySyncIdHash(userId, [syncIdHash], false);
		if(!entry || entry.deleted) {
			throw new CalDavError(404, "Not found");
		}
		if(ifMatch && ifMatch !== "*" && ifMatch.replace(/^(W\/)?"|"$/g, "") !== String(entry.syncDate)) {
			throw new CalDavError(412, "The resource was changed");
		}
		const changes = await this.loadChanges(userId, syncIdHash);
		[...changes.existing.keys()].forEach(key => changes.delete(key));
		await this.applyChanges(userId, changes);
	}

	private async loadChanges(userId: number, syncIdHash: string): Promise<TimeblockChanges> {
		return new TimeblockChanges(
			await this.calDavService.getTimeblocks(userId, [syncIdHash]),
			await this.calDavService.getProjects(userId),
			Date.now(),
		);
	}

	/**
	 * Stores [parsed] as the timeblock [syncIdHash] (which is [timeblock] if it exists) and its overrides
	 */
	private putSeries(changes: TimeblockChanges, syncIdHash: string, timeblock: TimeblockPayload | undefined, parsed: ParsedResource): void {
		const parent: TimeblockPayload = {
			...(timeblock ?? { id: 0, syncIdHash, lastChange: 0 }),
			...changes.getFields(parsed.master, timeblock?.projectId),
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
		const existingOverrides = new Map<string, OccurrenceOverrides>();
		if(timeblock) {
			const groups = groupOverrides(timeblock, [...changes.existing.values()].filter(entry => entry.overrideFor === syncIdHash));
			if(groups.isSeries) {
				for(const [day, group] of groups.byOccurrence) {
					existingOverrides.set(toDateValue(getEventTimes(timeblock, day).start), group);
				}
			}
		}

		// Overrides that the resource asks for (null for deleted occurrences)
		const wantedOverrides = new Map<string, ParsedEvent | null>();
		const { isOccurrence } = groupOverrides(parent, []);
		const firstStart = getEventTimes(parent, 0).start;
		const getDay = (date: DateTime) => calendarDaysBetween(firstStart, date);
		for(const exDate of parsed.recurrence?.exDates ?? []) {
			if(isOccurrence(getDay(exDate))) {
				wantedOverrides.set(toDateValue(exDate), null);
			}
		}
		for(const exception of parsed.exceptions) {
			const key = toDateValue(exception.recurrenceId);
			const isValid = isOccurrence(getDay(exception.recurrenceId));
			if(isValid && (!exception.event || toDateValue(exception.event.start) === key)) {
				wantedOverrides.set(key, exception.event);
				continue;
			}
			if(isValid) {
				wantedOverrides.set(key, null);
			}
			if(exception.event) {
				changes.save({
					// The syncIdHash is derived, so sending the same exception again updates the timeblock instead of creating another one
					id: 0,
					syncIdHash: hash(`${syncIdHash}|moved|${key}`),
					lastChange: 0,
					...changes.getFields(exception.event, parent.projectId),
					recurrence: RECURRENCE_NONE,
					endRecurrence: null,
					overrideFor: null,
					overrideDeletion: false,
				});
			}
		}

		for(const key of new Set([...existingOverrides.keys(), ...wantedOverrides.keys()])) {
			const existing = existingOverrides.get(key);
			const wanted = wantedOverrides.get(key);
			if(wanted === undefined) {
				// Removing an exception brings back the regular occurrence
				[existing!.replacement, ...existing!.others, ...existing!.deletions].forEach(entry => entry && changes.delete(entry.syncIdHash));
				continue;
			}

			const base: TimeblockPayload = {
				...(existing?.replacement ?? { id: 0, syncIdHash: createSyncIdHash(), lastChange: 0 }),
				recurrence: RECURRENCE_NONE,
				endRecurrence: null,
				overrideFor: syncIdHash,
			} as TimeblockPayload;
			if(wanted) {
				changes.save({ ...base, ...changes.getFields(wanted, parent.projectId), overrideDeletion: false });
				[...existing?.others ?? [], ...existing?.deletions ?? []].forEach(entry => changes.delete(entry.syncIdHash));
				continue;
			}
			existing?.others.forEach(entry => changes.delete(entry.syncIdHash));
			if(existing?.deletions.length) {
				if(existing.replacement) {
					changes.delete(existing.replacement.syncIdHash);
				}
			}
			else {
				// Deletion overrides store the times of the occurrence, like the client does
				const times = getEventTimes(parent, getDay(DateTime.fromISO(key, { zone: CALENDAR_ZONE })));
				changes.save({
					...base,
					description: parent.description,
					projectId: parent.projectId,
					date: toDateValue(times.start),
					startTime: toTimeValue(times.start),
					endTime: toTimeValue(times.end),
					overrideDeletion: true,
				});
			}
		}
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
		const created = [...changes.timeblocks.keys(), ...changes.projects.keys()].filter(syncIdHash => !changes.existing.has(syncIdHash));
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
			[...changes.deletions].map(syncIdHash => ({ syncIdHash, table: TIMEBLOCKS_TABLE, deleteDate: now })),
			now,
		);
	}
}
