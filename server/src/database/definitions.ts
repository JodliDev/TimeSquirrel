import { User, UserTable } from "./tables/User";
import { DatabaseInstructions } from "sqlmorpheus";

export interface KyselyDatabase {
  User: User;
}

export const SqlMorpheusInstructions: DatabaseInstructions = {
	dialect: "Sqlite",
	version: 1,
	tables: [UserTable]
};