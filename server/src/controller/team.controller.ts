import { Body, Controller, Inject, Post, UseGuards } from "@nestjs/common";
import { TeamService } from "../services/team.service";
import { ServerResponse } from "../ServerResponse";
import { Payment, SessionGuard } from "../auth/session.guard";
import { CurrentScope } from "../auth/user.decorator";
import { UserScope } from "../auth/scope";

/** Teams and joining them (see TeamService). Accessible without payment, since a team subscription can unlock the sync */
@UseGuards(SessionGuard)
@Controller("api/team")
export class TeamController {
	@Inject(TeamService)
	private readonly teamService: TeamService;
	
	constructor(teamService: TeamService) {
		this.teamService = teamService;
	}
	
	@Post("request")
	async request(@CurrentScope() scope: UserScope): Promise<ServerResponse> {
		return this.teamService.request(scope);
	}
	
	@Post("cancel")
	async cancel(@CurrentScope() scope: UserScope, @Body("joinSecret") joinSecret?: string): Promise<ServerResponse> {
		return this.teamService.cancel(scope, joinSecret);
	}
	
	@Payment(true)
	@Post("search")
	async search(@CurrentScope() scope: UserScope, @Body("joinCode") joinCode?: string): Promise<ServerResponse> {
		return this.teamService.search(scope, joinCode);
	}
	
	@Payment(true)
	@Post("approve")
	async approve(@CurrentScope() scope: UserScope, @Body("joinCode") joinCode?: string): Promise<ServerResponse> {
		return this.teamService.approve(scope, joinCode);
	}
	
	@Payment(true)
	@Post("createTeam")
	async createTeam(@CurrentScope() scope: UserScope, @Body("teamLabel") teamLabel?: string): Promise<ServerResponse> {
		return this.teamService.createTeam(scope, teamLabel);
	}
	
	@Post("leaveTeam")
	async leaveTeam(@CurrentScope() scope: UserScope): Promise<ServerResponse> {
		return this.teamService.leaveTeam(scope);
	}
	
	@Payment(true)
	@Post("setPermission")
	async setPermission(
		@CurrentScope() scope: UserScope,
		@Body("targetUserId") targetUserId?: number,
		@Body("permissions") permissions?: unknown,
	): Promise<ServerResponse> {
		return this.teamService.setPermission(scope, targetUserId, permissions);
	}
	
	@Payment(true)
	@Post("removeUser")
	async removeUser(@CurrentScope() scope: UserScope, @Body("targetUserId") targetUserId?: number): Promise<ServerResponse> {
		return this.teamService.removeUser(scope, targetUserId);
	}
	
	@Post("getJoinInfo")
	async getJoinInfo(@CurrentScope() scope: UserScope): Promise<ServerResponse> {
		return this.teamService.getJoinInfo(scope);
	}
	
	@Post("getInfo")
	async getInfo(@CurrentScope() scope: UserScope): Promise<ServerResponse> {
		return this.teamService.getInfo(scope);
	}
	
	@Payment(true)
	@Post("setLabel")
	async setLabel(@CurrentScope() scope: UserScope, @Body("teamLabel") teamLabel?: string): Promise<ServerResponse> {
		return this.teamService.setLabel(scope, teamLabel);
	}
	
	// Accessible without payment, so that a team subscription can unlock the sync of a locked team
	@Post("setPurchaseId")
	async setPurchaseId(
		@CurrentScope() scope: UserScope,
		@Body("purchaseId") purchaseId?: unknown,
		@Body("shop") shop?: unknown,
	): Promise<ServerResponse> {
		return this.teamService.setPurchaseId(scope, purchaseId, shop);
	}

}
