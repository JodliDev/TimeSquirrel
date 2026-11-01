import { Generated, Insertable } from "kysely";
import { ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

/**
 * A synced change that was not applied to the CalDAV entries yet. They are applied on the next CalDAV request of the user.
 */
export interface CalDavPendingChange {
	calDavPendingChangeId: Generated<number>;
	userId: number;
	// `timeblocks` (syncIdHash of the changed timeblock or of the timeblock of a changed override) or `projects`
	tableName: string;
	syncIdHash: string;
}

@TableClass("CalDavPendingChange", "calDavPendingChangeId")
export class CalDavPendingChangeTable implements Insertable<CalDavPendingChange> {
	calDavPendingChangeId: number = 0;
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	userId: number = 0;
	tableName: string = "";
	syncIdHash: string = "";
}
