import { UserTable } from "./tables/User";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
  User: UserTable;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 1,
	tables: [UserTable]
};