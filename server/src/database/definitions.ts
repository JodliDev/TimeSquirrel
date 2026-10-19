import { User, UserTable } from "./tables/User";
import { Session, SessionTable } from "./tables/Session";
import { SyncEntry, SyncEntryTable } from "./tables/SyncEntry";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
	User: User;
	Session: Session;
	SyncEntry: SyncEntry;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 1,
	tables: [UserTable, SessionTable, SyncEntryTable]
};