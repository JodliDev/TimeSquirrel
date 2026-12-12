import { Generated, Insertable } from "kysely";
import { DataType, TableClass } from "sqlmorpheus";

/** A team whose members share all projects marked with `isTeam` (and their entries) */
export interface Team {
	teamId: number;
	/** Random secret of the team. Never sent to the client, which only gets its hash (see getTeamToken in hash.ts) */
	teamPassword: string;
	teamLabel: string;
	/** Shop (see Shop in revenue-cat.service.ts) of the team subscription, null if none was bought yet */
	shop: string | null;
	/** Until when the team subscription is paid for */
	paymentExpiresDate: Generated<number>;
	/** Whether the team has an active subscription (copied into Session.hasTeamPayment of all members) */
	hasTeamPayment: Generated<boolean>;
}

@TableClass("Teams", "teamId")
export class TeamTable implements Insertable<Team> {
	teamId: number = 0;
	teamPassword: string = "";
	teamLabel: string = "";
	@DataType("string")
	shop: string | null = null;
	paymentExpiresDate: number = 0;
	hasTeamPayment: boolean = false;
}
