import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, Index, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

/**
 * A link that gives anyone who holds [token] access to the tasks of a personal project of [userId] (see ShareService).
 * The tasks stay normal entries of the owner, so the owner receives changes made through the link with the normal sync.
 */
export interface ProjectShare {
	projectShareId: Generated<number>;
	/** Owner of the project */
	userId: number;
	/** syncIdHash of the shared project (a personal project of {@link userId}) */
	projectIdHash: string;
	/** Part of the share link. Stored as is, so the owner can copy the link again */
	token: string;
	/** Whether tasks can be created through the link */
	canCreate: Generated<boolean>;
	/** Whether tasks can be changed through the link */
	canEdit: Generated<boolean>;
	/** Whether tasks can be deleted through the link */
	canDelete: Generated<boolean>;
	createdDate: number;
	/** After this point in time the link does not work anymore. Null if it never expires */
	expires: number | null;
}

@Index<ProjectShareTable>(["token"], { unique: true })
@Index<ProjectShareTable>(["userId", "projectIdHash"])
@TableClass("ProjectShares", "projectShareId")
export class ProjectShareTable implements Insertable<ProjectShare> {
	projectShareId: number = 0;
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	userId: number = 0;
	projectIdHash: string = "";
	token: string = "";
	canCreate: boolean = false;
	canEdit: boolean = false;
	canDelete: boolean = false;
	@DataType("dateTime")
	createdDate: number = 0;
	@DataType("number")
	expires: number | null = null;
}
