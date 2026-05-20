import { Generated } from 'kysely';

export interface UserTable {
  userId: Generated<number>;
  userName: string;
  password: string;
}

export interface Database {
  User: UserTable;
}
