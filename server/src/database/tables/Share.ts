import { Generated, Insertable } from "kysely";
import { DataType, ForeignKey, Index, TableClass } from "sqlmorpheus";
import { UserTable } from "./User";

/** What a share link gives access to (see ShareService) */
export const SHARE_TYPES = ["project", "task"] as const;
export type ShareType = typeof SHARE_TYPES[number];

/**
 * A link that gives anyone who holds [token] access to an entry of [userId] (see ShareService):
 * - `project`: all tasks of the personal project [entryIdHash]
 * - `task`: only the personal task [entryIdHash]
 *
 * The tasks stay normal entries of the owner, so the owner receives changes made through the link with the normal sync.
 */
export interface Share {
	shareId: Generated<number>;
	/** Owner of the shared entry */
	userId: number;
	shareType: ShareType;
	/** syncIdHash of the shared entry (a personal entry of {@link userId}, see {@link shareType}) */
	entryIdHash: string;
	/**
	 * syncIdHash of the project of the shared tasks: the shared project itself, or the current project of the shared task
	 * (updated when the task is moved, see SyncService). Lets the shares of a project and its tasks be found together
	 */
	projectIdHash: string;
	/** Part of the share link. Stored as is, so the owner can copy the link again */
	token: string;
	/** Whether tasks can be created through the link (only for projects) */
	canCreate: Generated<boolean>;
	/** Whether tasks can be changed through the link */
	canEdit: Generated<boolean>;
	/** Whether tasks can be deleted through the link */
	canDelete: Generated<boolean>;
	createdDate: number;
	/** After this point in time the link does not work anymore. Null if it never expires */
	expires: number | null;
}

@Index<ShareTable>(["token"], { unique: true })
@Index<ShareTable>(["userId", "shareType", "entryIdHash"])
@Index<ShareTable>(["userId", "projectIdHash"])
@TableClass("Shares", "shareId")
export class ShareTable implements Insertable<Share> {
	shareId: number = 0;
	@ForeignKey(UserTable, "userId", { onDelete: "CASCADE" })
	userId: number = 0;
	// Shares that existed before the type was added are shares of projects
	shareType: ShareType = "project";
	entryIdHash: string = "";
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
