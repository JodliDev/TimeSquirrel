import { PROJECT_TABLE, SyncChanges } from "../services/sync.service";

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

/**
 * Creates the project [calendarId] for a new CalDav calendar or changes the [existing] project.
 * Empty or invalid [values] keep the existing (or default) value.
 */
export function calendarValuesToPayload(calendarId: string, values: CalendarValues, existing?: ProjectPayload): SyncChanges {
	const name = values.name?.trim();
	const color = values.color === undefined ? undefined : hexToArgb(values.color);
	const project: ProjectPayload = {
		// The client needs an id, but replaces it with its own
		id: existing?.id ?? 0,
		syncIdHash: calendarId,
		lastChange: Date.now(),
		name: name || existing?.name || calendarId,
		color: color ?? existing?.color ?? DEFAULT_PROJECT_COLOR,
	};
	
	return { updates: { [PROJECT_TABLE]: [project] } };
}

/**
 * Deletes the project [calendarId] and everything that belongs to it (timeblocks, recordings and tasks).
 * The client deletes them via cascade, but they need to be deleted on the server as well,
 * so they are not sent to new devices (without their project) and their events disappear.
 */
export function bundleCalendarDeletion(calendarId: string): SyncChanges {
	const deleteDate = Date.now();
	return {
		deletions: [
			{ syncIdHash: calendarId, table: PROJECT_TABLE, deleteDate },
		],
	};
}
