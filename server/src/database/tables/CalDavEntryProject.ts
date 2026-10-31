import { Generated, Insertable } from "kysely";
import { ForeignKey, TableClass } from "sqlmorpheus";
import { CalDavEntryTable } from "./CalDavEntry";

/**
 * Lookup table of all projects used by a {@link CalDavEntry} (its timeblock and all of its overrides).
 */
export interface CalDavEntryProject {
	calDavEntryProjectId: Generated<number>;
	calDavEntryId: number;
	projectSyncIdHash: string;
}

@TableClass("CalDavEntryProject", "calDavEntryProjectId")
export class CalDavEntryProjectTable implements Insertable<CalDavEntryProject> {
	calDavEntryProjectId: number = 0;
	@ForeignKey(CalDavEntryTable, "calDavEntryId", { onDelete: "CASCADE" })
	calDavEntryId: number = 0;
	projectSyncIdHash: string = "";
}
