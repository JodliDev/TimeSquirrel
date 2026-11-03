import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

/**
 * A calendar object resource that was removed from a calendar (deleted or moved to another calendar),
 * so sync-collection reports can return it as deleted. Removed again when the resource reappears in the calendar.
 */
export interface CalDavTombstone {
	calDavTombstoneId: Generated<number>;
	userId: number;
	// syncIdHash of the project of the calendar
	calendarId: string;
	// Name of the removed resource (see `SyncEntry.calDavResourceId`)
	resourceId: string;
	syncDate: number;
}

@TableClass("CalDavTombstone", "calDavTombstoneId")
export class CalDavTombstoneTable implements Insertable<CalDavTombstone> {
	calDavTombstoneId: number = 0;
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	userId: number = 0;
	calendarId: string = "";
	resourceId: string = "";
	@DataType("dateTime")
	syncDate: number = 0;
}
