import { Body, Controller, Inject, Post, UseGuards } from "@nestjs/common";
import { TeamService } from "./team.service";
import { ServerResponse } from "./ServerResponse";
import { Payment, SessionGuard } from "./auth/session.guard";
import { CurrentScope } from "./auth/user.decorator";
import { UserScope } from "./auth/scope";

/** Teams and joining them (see TeamService). Accessible without payment, since a team subscription can unlock the sync */
@UseGuards(SessionGuard)
@Payment(true)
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
	
	@Post("status")
	async status(@CurrentScope() scope: UserScope, @Body("joinSecret") joinSecret?: string): Promise<ServerResponse> {
		return this.teamService.status(scope, joinSecret);
	}
	
	@Post("accept")
	async accept(@CurrentScope() scope: UserScope, @Body("joinSecret") joinSecret?: string): Promise<ServerResponse> {
		return this.teamService.accept(scope, joinSecret);
	}
	
	@Post("reject")
	async reject(@CurrentScope() scope: UserScope, @Body("joinSecret") joinSecret?: string): Promise<ServerResponse> {
		return this.teamService.reject(scope, joinSecret);
	}
	
	@Post("search")
	async search(@CurrentScope() scope: UserScope, @Body("joinCode") joinCode?: string): Promise<ServerResponse> {
		return this.teamService.search(scope, joinCode);
	}
	
	@Post("approve")
	async approve(@CurrentScope() scope: UserScope, @Body("joinCode") joinCode?: string): Promise<ServerResponse> {
		return this.teamService.approve(scope, joinCode);
	}
	
	@Post("createTeam")
	@Payment(true)
	async createTeam(@CurrentScope() scope: UserScope, @Body("teamLabel") teamLabel?: string): Promise<ServerResponse> {
		return this.teamService.createTeam(scope, teamLabel);
	}
	
	@Post("leaveTeam")
	async leaveTeam(@CurrentScope() scope: UserScope): Promise<ServerResponse> {
		return this.teamService.leaveTeam(scope);
	}
	
	@Post("setPermission")
	async setPermission(
		@CurrentScope() scope: UserScope,
		@Body("targetUserId") targetUserId?: number,
		@Body("permissions") permissions?: unknown,
	): Promise<ServerResponse> {
		return this.teamService.setPermission(scope, targetUserId, permissions);
	}
	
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
	
	@Post("setLabel")
	async setLabel(@CurrentScope() scope: UserScope, @Body("teamLabel") teamLabel?: string): Promise<ServerResponse> {
		return this.teamService.setLabel(scope, teamLabel);
	}
	
	@Post("confirmPayment")
	async confirmPayment(@CurrentScope() scope: UserScope, @Body("shop") shop?: string): Promise<ServerResponse> {
		return this.teamService.confirmPayment(scope, shop);
	}
}
