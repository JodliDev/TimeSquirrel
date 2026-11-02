import colorNames from "color-name";
import nearestColor from "nearest-color";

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
 * Project data that is used for calendar events (from the `Project` cache)
 */
export interface CalendarProject {
	syncIdHash: string;
	name: string;
	// CSS color name
	cssColor: string;
}

const findCssColor = nearestColor.from(Object.fromEntries(
	Object.entries(colorNames).map(([name, [r, g, b]]) => [name, { r, g, b }]),
));

/**
 * Returns the CSS color name that is closest to the ARGB [color]
 */
export function toCssColor(color: number): string {
	return findCssColor({ r: (color >> 16) & 0xFF, g: (color >> 8) & 0xFF, b: color & 0xFF }).name;
}
