import { Generated, Insertable } from "kysely";
import { ForeignKey, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

/**
 * Cache of the project data that CalDAV needs, so it does not have to be parsed from the payloads in `SyncEntry`.
 * Only kept up to date for users with CalDAV entries (it is refilled when all entries of a user are rebuilt).
 */
export interface Project {
	projectId: Generated<number>;
	userId: number;
	syncIdHash: string;
	name: string;
	// ARGB value
	color: number;
	// Nearest CSS color name, as iCalendar only supports those (RFC 7986)
	cssColor: string;
}

@TableClass("Project", "projectId")
export class ProjectTable implements Insertable<Project> {
	projectId: number = 0;
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	userId: number = 0;
	syncIdHash: string = "";
	name: string = "";
	color: number = 0;
	cssColor: string = "";
}
