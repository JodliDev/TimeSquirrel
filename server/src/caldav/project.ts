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
 * Project data that is used for calendars and their events (from the payload of the project)
 */
export interface CalendarProject {
	syncIdHash: string;
	name: string;
	// ARGB value
	color: number;
}

/**
 * Returns the ARGB [color] as `#RRGGBB` (the format of the calendar-color property)
 */
export function toHexColor(color: number): string {
	return "#" + (color & 0xFFFFFF).toString(16).padStart(6, "0").toUpperCase();
}

/**
 * Parses a calendar-color property (`#RRGGBB` or `#RRGGBBAA`) into an opaque ARGB value. Returns undefined for other values
 */
export function parseHexColor(value?: string): number | undefined {
	const match = /^#([0-9a-f]{6})([0-9a-f]{2})?$/i.exec(value?.trim() ?? "");
	return match ? (0xFF000000 | parseInt(match[1], 16)) >>> 0 : undefined;
}
