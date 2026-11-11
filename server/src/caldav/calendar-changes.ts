import { Kysely, Transaction } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import type { SyncChanges } from "../sync.service";
import { CalDavError } from "./timeblock-ics";

type Database = Kysely<KyselyDatabase> | Transaction<KyselyDatabase>;

export const PROJECT_TABLE = "projects";
/** Same as `brandOrange` of the client (see `client/lib/theme.dart`), which is the default color of new projects */
const DEFAULT_PROJECT_COLOR = 0xFFE8742B;

/** Payload of a project as sent by the client (see `client/lib/database/tables.dart`) */
export interface ProjectPayload {
	id: number;
	syncIdHash: string;
	lastChange: number;
	name: string;
	/** ARGB */
	color: number;
}

/** Calendar properties that can be set by a CalDav client (others are ignored, since projects cannot store them) */
export interface CalendarValues {
	name?: string;
	color?: string;
}

/** Converts an ARGB integer (as stored by the client) into `#RRGGBB` */
export function argbToHex(argb: unknown): string {
	const value = typeof argb === "number" ? argb : 0;
	return `#${(value & 0xFFFFFF).toString(16).padStart(6, "0").toUpperCase()}`;
}

/**
 * Converts a CalDav color (`#RRGGBB` or `#RRGGBBAA`, as sent by Apple clients) into an ARGB integer.
 * @returns undefined if [hex] is not a valid color
 */
export function hexToArgb(hex: string): number | undefined {
	const match = /^#?([0-9a-f]{6})([0-9a-f]{2})?$/i.exec(hex.trim());
	if(!match) {
		return undefined;
	}
	const alpha = match[2] ? parseInt(match[2], 16) : 0xFF;
	// `>>> 0` keeps the value unsigned (like Color.toARGB32() of the client)
	return ((alpha << 24) | parseInt(match[1], 16)) >>> 0;
}

/** Applies [values] to [project]. Empty or invalid values keep the existing value */
function applyCalendarValues(project: ProjectPayload, values: CalendarValues): ProjectPayload {
	const name = values.name?.trim();
	const color = values.color === undefined ? undefined : hexToArgb(values.color);
	return {
		...project,
		name: name || project.name,
		color: color ?? project.color,
		lastChange: Date.now(),
	};
}

/** [project] as a sync change (in the format the client sends it) */
function projectChanges(project: ProjectPayload): SyncChanges {
	return { updates: { [PROJECT_TABLE]: [project] } };
}

/** Creates the project [calendarId] for a new CalDav calendar */
export async function collectCalendarCreation(db: Database, userId: number, calendarId: string, values: CalendarValues): Promise<SyncChanges> {
	const existingEntry = await db
		.selectFrom("SyncEntry")
		.select("syncIdHash")
		.where("userId", "=", userId)
		.where("syncIdHash", "=", calendarId)
		.executeTakeFirst();
	if(existingEntry) {
		// RFC 4791 section 5.3.1.1: resource-must-be-null
		throw new CalDavError(405, "The calendar id is already in use");
	}
	const project: ProjectPayload = {
		// The client needs an id, but replaces it with its own
		id: 0,
		syncIdHash: calendarId,
		lastChange: 0,
		name: calendarId,
		color: DEFAULT_PROJECT_COLOR,
	};
	return projectChanges(applyCalendarValues(project, values));
}

/** Changes name and / or color of the project [calendarId] */
export async function collectCalendarUpdate(db: Database, userId: number, calendarId: string, values: CalendarValues): Promise<SyncChanges> {
	const entry = await db
		.selectFrom("SyncEntry")
		.select("payload")
		.where("userId", "=", userId)
		.where("tableName", "=", PROJECT_TABLE)
		.where("syncIdHash", "=", calendarId)
		.executeTakeFirst();
	if(!entry) {
		throw new CalDavError(404, "Calendar not found");
	}
	return projectChanges(applyCalendarValues(JSON.parse(entry.payload) as ProjectPayload, values));
}

/**
 * Deletes the project [calendarId] and everything that belongs to it (timeblocks, recordings and tasks).
 * The client deletes them via cascade, but they need to be deleted on the server as well,
 * so they are not sent to new devices (without their project) and their events disappear.
 */
export async function collectCalendarDeletion(db: Database, userId: number, calendarId: string): Promise<SyncChanges> {
	const children = await db
		.selectFrom("SyncEntry")
		.select(["syncIdHash", "tableName"])
		.where("userId", "=", userId)
		.where("projectIdHash", "=", calendarId)
		.execute();
	const deleteDate = Date.now();
	return {
		deletions: [
			...children.map(child => ({ syncIdHash: child.syncIdHash, table: child.tableName, deleteDate })),
			{ syncIdHash: calendarId, table: PROJECT_TABLE, deleteDate },
		],
	};
}
