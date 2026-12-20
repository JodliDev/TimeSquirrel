import { Inject, Injectable } from "@nestjs/common";
import { Kysely, Transaction } from "kysely";
import { SqliteError } from "better-sqlite3";
import { randomInt } from "crypto";
import { KyselyDatabase } from "../database/definitions";
import { ServerResponse } from "../ServerResponse";
import { hashSecret } from "../hash";
import { JoinService, MAX_SEARCHES_PER_WINDOW, normalizeJoinCode, minCodeDate, RATE_LIMIT_WINDOW_MS } from "./join.service";
import { RateLimitService } from "./rate-limit.service";
import { PaymentService } from "./payment.service";
import { groupPayloads } from "./sync.service";
import { isTeamAdmin, UserScope, visibleTo } from "../auth/scope";
import {
	DEFAULT_MEMBER_PERMISSIONS,
	TEAM_CREATOR_PERMISSIONS,
	TEAM_PERMISSION_COLUMNS,
	type TeamPermissions,
	toTeamPermissions,
} from "../database/tables/TeamPermission";
import { JoinRequest } from "../database/tables/JoinRequest";
import { SyncNotifier } from "./sync-notifier.service";

/** Random team ids have at least 5 digits and fit into a signed 32 bit integer (same as user ids) */
const MIN_TEAM_ID = 10_000;
const MAX_TEAM_ID = 2_147_483_647;
const MAX_TEAM_ID_ATTEMPTS = 10;
const MAX_LABEL_LENGTH = 100;

const NOT_IN_TEAM: ServerResponse = { success: false, message: "notInTeam" };
const ALREADY_IN_TEAM: ServerResponse = { success: false, message: "alreadyInTeam" };
const NO_PERMISSION: ServerResponse = { success: false, message: "errorNoPermission" };
const LAST_ADMIN: ServerResponse = { success: false, message: "lastAdmin" };
const JOIN_CODE_INVALID: ServerResponse = { success: false, message: "joinCodeInvalid" };
const TEAM_FULL: ServerResponse = { success: false, message: "teamFull" };

function isPrimaryKeyConstraintError(e: unknown): boolean {
	return e instanceof SqliteError && (e.code === "SQLITE_CONSTRAINT_PRIMARYKEY" || e.code === "SQLITE_CONSTRAINT_UNIQUE");
}

/**
 * Teams and their members. Projects marked with `isTeam` (and their entries) are synced with all members (see SyncService).
 *
 * An existing user joins a team similar to a new device joining a user (see JoinService):
 * 1. The user creates a request ({@link request}) and shows its join code (or cancels it again: {@link cancel}).
 * 2. A team admin claims the request via the join code ({@link search}) and approves it ({@link approve}),
 *    which adds the user to the team. The user receives the team with its next sync.
 * Team requests are stored as {@link JoinRequest} with `isTeam` and are valid for a week.
 */
/** Returns [permissions] if it is an object of {@link TeamPermissions} (missing ones are false), undefined otherwise */
function parsePermissions(permissions: unknown): TeamPermissions | undefined {
	if(typeof permissions !== "object" || permissions === null || Array.isArray(permissions)) {
		return undefined;
	}
	
	return toTeamPermissions(permissions as Record<string, unknown> as Parameters<typeof toTeamPermissions>[0]);
}

@Injectable()
export class TeamService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;

	@Inject(JoinService)
	private readonly joinService: JoinService;

	@Inject(RateLimitService)
	private readonly rateLimit: RateLimitService;

	@Inject(PaymentService)
	private readonly paymentService: PaymentService;

	@Inject(SyncNotifier)
	private readonly syncNotifier: SyncNotifier;

	constructor(
		db: Kysely<KyselyDatabase>,
		joinService: JoinService,
		rateLimit: RateLimitService,
		paymentService: PaymentService,
		syncNotifier: SyncNotifier,
	) {
		this.db = db;
		this.joinService = joinService;
		this.rateLimit = rateLimit;
		this.paymentService = paymentService;
		this.syncNotifier = syncNotifier;
	}

	private async hasPendingRequest(userId: number): Promise<boolean> {
		const request = await this.joinService.selectValidRequests(true)
			.where("requestingUserId", "=", userId)
			.executeTakeFirst();
		return !!request;
	}

	private async countAdmins(trx: Transaction<KyselyDatabase>, teamId: number): Promise<number> {
		const result = await trx
			.selectFrom("TeamPermissions")
			.select((eb) => eb.fn.countAll<number>().as("count"))
			.where("teamId", "=", teamId)
			.where("isAdmin", "=", true)
			.executeTakeFirstOrThrow();
		return Number(result.count);
	}

	private async loadMembership(trx: Transaction<KyselyDatabase>, teamId: number, userId: number) {
		return await trx
			.selectFrom("TeamPermissions")
			.select(["teamPermissionId", "isAdmin"])
			.where("teamId", "=", teamId)
			.where("userId", "=", userId)
			.executeTakeFirst();
	}

	/** Creates a team request (with the userLabel of [scope] as description) for a user that is not part of a team yet. */
	async request(scope: UserScope): Promise<ServerResponse> {
		if(scope.teamId !== null) {
			return ALREADY_IN_TEAM;
		}
		if(await this.hasPendingRequest(scope.userId)) {
			return { success: false, message: "pendingTeamRequest" };
		}
		const user = await this.db
			.selectFrom("User")
			.select("userLabel")
			.where("userId", "=", scope.userId)
			.executeTakeFirstOrThrow();
		const request = await this.joinService.createRequest({
			newDescription: user.userLabel,
			isTeam: true,
			requestingUserId: scope.userId,
		});
		if(!request) {
			return { success: false, message: "tooManyRequests" };
		}
		return { success: true, data: { joinSecret: request.joinSecret, joinCode: request.joinCode } };
	}

	/** Removes the pending team request of the user of [scope] (cancelled by the requesting user) */
	async cancel(scope: UserScope, joinSecret?: string): Promise<ServerResponse> {
		if(joinSecret) {
			await this.db
				.deleteFrom("JoinRequests")
				.where("joinSecretHash", "=", hashSecret(joinSecret))
				.where("isTeam", "=", true)
				.where("requestingUserId", "=", scope.userId)
				.execute();
		}
		return { success: true };
	}

	/**
	 * Claims the team request of [joinCode] for the team of [scope] (admins only) and returns the label of the requesting user.
	 * A request can only be claimed once, so a request that was claimed by someone else is reported as invalid.
	 */
	async search(scope: UserScope, joinCode?: string): Promise<ServerResponse> {
		if(!isTeamAdmin(scope)) {
			return NO_PERMISSION;
		}
		// Counted after the permission check, so others can not use up the limit of a user
		if(!(await this.rateLimit.consume("teamSearch", scope.userId, MAX_SEARCHES_PER_WINDOW, RATE_LIMIT_WINDOW_MS))) {
			return { success: false, message: "tooManyRequests" };
		}
		const normalizedJoinCode = normalizeJoinCode(joinCode);
		const request = normalizedJoinCode
			? await this.joinService.selectValidRequests(true)
				.where("joinCode", "=", normalizedJoinCode)
				.where("teamId", "is", null)
				.where("codeDate", ">", minCodeDate(true))
				.executeTakeFirst()
			: undefined;
		if(!request) {
			return JOIN_CODE_INVALID;
		}

		const result = await this.db
			.updateTable("JoinRequests")
			.set({ claimedUserId: scope.userId, teamId: scope.teamId })
			.where("joinRequestId", "=", request.joinRequestId)
			// Prevents claiming a request that was claimed by a parallel request in the meantime
			.where("teamId", "is", null)
			.executeTakeFirst();
		if(Number(result.numUpdatedRows) === 0) {
			return JOIN_CODE_INVALID;
		}
		return { success: true, data: { newDescription: request.newDescription } };
	}

	/**
	 * Approves the team request of [joinCode] (admins only), which has to be claimed by [scope] before:
	 * The requesting user is added to the team (with the default permissions) and the request is removed.
	 * The requesting user can not be part of another team, since users with a pending request can not join or create one.
	 */
	async approve(scope: UserScope, joinCode?: string): Promise<ServerResponse> {
		if(!isTeamAdmin(scope)) {
			return NO_PERMISSION;
		}
		const teamId = scope.teamId!;
		const normalizedJoinCode = normalizeJoinCode(joinCode);
		const request = normalizedJoinCode
			? await this.joinService.selectValidRequests(true)
				.where("joinCode", "=", normalizedJoinCode)
				.where("claimedUserId", "=", scope.userId)
				.where("teamId", "=", teamId)
				.executeTakeFirst()
			: undefined;
		const requestingUserId = request?.requestingUserId;
		if(!request || requestingUserId == null) {
			return JOIN_CODE_INVALID;
		}
		const result = await this.db.transaction().execute(async (trx): Promise<ServerResponse> => {
			const team = await trx.selectFrom("Teams").select(["hasTeamPayment", "purchaseId", "memberLimit"]).where("teamId", "=", teamId).executeTakeFirstOrThrow();
			// The request is kept, so it can be approved after the team subscription was upgraded
			if(team.memberLimit !== null && await this.paymentService.countMembers(trx, teamId) >= team.memberLimit) {
				return TEAM_FULL;
			}
			const deleted = await trx.deleteFrom("JoinRequests").where("joinRequestId", "=", request.joinRequestId).executeTakeFirst();
			if(Number(deleted.numDeletedRows) === 0) { // Approved (or cancelled) by a parallel request
				return JOIN_CODE_INVALID;
			}
			await trx.insertInto("TeamPermissions").values({ teamId, userId: requestingUserId, ...DEFAULT_MEMBER_PERMISSIONS }).execute();
			if(team.purchaseId !== null) { // So the new member loads the purchase id of the team
				await this.paymentService.incrementPurchaseIdVersion(trx, requestingUserId);
			}
			// noinspection PointlessBooleanExpressionJS: Returned as 0 or 1 by sqlite
			await this.paymentService.setTeamPaymentOfUser(trx, requestingUserId, !!team.hasTeamPayment);
			return { success: true };
		});
		if(result.success) {
			// The devices of the new member receive the team with their next sync
			await this.syncNotifier.refreshUser(requestingUserId);
		}
		return result;
	}


	/** Creates a team with the user of [scope] as admin. Refused if the user is in a team or has pending team requests. */
	async createTeam(scope: UserScope, teamLabel?: string): Promise<ServerResponse> {
		if(scope.teamId !== null) {
			return ALREADY_IN_TEAM;
		}
		if(!teamLabel || teamLabel.length > MAX_LABEL_LENGTH) {
			return { success: false, message: "labelInvalid" };
		}
		if(await this.hasPendingRequest(scope.userId)) {
			return { success: false, message: "pendingTeamRequest" };
		}
		for(let attempt = 1; attempt < MAX_TEAM_ID_ATTEMPTS; ++attempt) {
			const teamId = randomInt(MIN_TEAM_ID, MAX_TEAM_ID + 1);
			try {
				await this.db.transaction().execute(async (trx) => {
					await trx.insertInto("Teams").values({ teamId, teamLabel: teamLabel, shop: null }).execute();
					await trx.insertInto("TeamPermissions")
						.values({ teamId, userId: scope.userId, ...TEAM_CREATOR_PERMISSIONS })
						.execute();
				});
				return { success: true, data: { teamId, teamLabel: teamLabel } };
			}
			catch(e) {
				if(!isPrimaryKeyConstraintError(e)) {
					throw e;
				}
			}
		}
		return { success: false, message: "errorUnknown" };
	}

	/**
	 * Removes [userId] from the team [teamId]. The team is deleted (with all its entries) if no member is left.
	 * Refused if [userId] is the last admin and other members are left.
	 * If [userId] set the purchase id of the team (see Team.purchaseIdOwner), it is removed together with the team subscription.
	 */
	private async removeMember(teamId: number, userId: number): Promise<ServerResponse> {
		let refreshesTeam = false;
		const result = await this.db.transaction().execute(async (trx): Promise<ServerResponse> => {
			const members = await trx
				.selectFrom("TeamPermissions")
				.select(["userId", "isAdmin"])
				.where("teamId", "=", teamId)
				.execute();
			const member = members.find((m) => m.userId === userId);
			if(!member) {
				return { success: false, message: "userNotInTeam" };
			}
			const otherMembers = members.filter((m) => m.userId !== userId);
			if(!otherMembers.length) { // The team is empty now
				// Deletes the TeamPermissions, SyncEntries, Deletions and JoinRequests of the team as well
				await trx.deleteFrom("Teams").where("teamId", "=", teamId).execute();
				// The sessions are not deleted with the team, so they would keep the team subscription
				await this.paymentService.setTeamPaymentOfUser(trx, userId, false);
				return { success: true };
			}
			if(member.isAdmin && !otherMembers.some((m) => m.isAdmin)) {
				return LAST_ADMIN;
			}
			const team = await trx
				.selectFrom("Teams")
				.select(["purchaseId", "purchaseIdOwner", "hasTeamPayment"])
				.where("teamId", "=", teamId)
				.executeTakeFirstOrThrow();
			const removesPurchaseId = team.purchaseIdOwner === userId;
			if(removesPurchaseId) {
				// Before the member is removed, so the version of the removed member is incremented as well
				await this.paymentService.removeTeamPurchaseId(trx, teamId);
			}
			else if(team.purchaseId !== null) {
				await this.paymentService.incrementPurchaseIdVersion(trx, userId);
			}
			await trx
				.deleteFrom("TeamPermissions")
				.where("teamId", "=", teamId)
				.where("userId", "=", userId)
				.execute();
			
			await this.paymentService.setTeamPaymentOfUser(trx, userId, false);
			if(removesPurchaseId) {
				await this.paymentService.setTeamPaymentOfMembers(trx, teamId, false);
				// Also when the team was not paid for: the members have to load the removed purchase id
				refreshesTeam = true;
			}
			else {
				// The team might be within its member limit again
				// noinspection PointlessBooleanExpressionJS: Returned as 0 or 1 by sqlite
				refreshesTeam = await this.paymentService.updateTeamPayment(trx, teamId) !== !!team.hasTeamPayment;
			}
			
			return { success: true };
		});
		if(result.success) {
			// The devices of the removed member leave the team with their next sync
			await this.syncNotifier.refreshUser(userId);
			if(refreshesTeam) {
				this.syncNotifier.refreshTeam(teamId);
			}
		}
		return result;
	}

	/** Removes the user of [scope] from its team (see {@link removeMember}) */
	async leaveTeam(scope: UserScope): Promise<ServerResponse> {
		if(scope.teamId === null) {
			return NOT_IN_TEAM;
		}
		return this.removeMember(scope.teamId, scope.userId);
	}

	/** Removes [userId] from the team of [scope] (admins only, see {@link removeMember}) */
	async removeUser(scope: UserScope, userId?: number): Promise<ServerResponse> {
		if(!isTeamAdmin(scope)) {
			return NO_PERMISSION;
		}
		if(typeof userId !== "number") {
			return { success: false, message: "userNotInTeam" };
		}
		return this.removeMember(scope.teamId!, userId);
	}

	/**
	 * Sets all [permissions] of [userId] in the team of [scope] (admins only). Missing permissions are removed.
	 * Refused if it would demote the last admin.
	 */
	async setPermission(scope: UserScope, userId?: number, permissions?: unknown): Promise<ServerResponse> {
		if(!isTeamAdmin(scope)) {
			return NO_PERMISSION;
		}
		const newPermissions = parsePermissions(permissions);
		if(!newPermissions) {
			return { success: false, message: "permissionInvalid" };
		}
		const teamId = scope.teamId!;
		const result = await this.db.transaction().execute(async (trx): Promise<ServerResponse> => {
			const member = typeof userId === "number" ? await this.loadMembership(trx, teamId, userId) : undefined;
			if(!member) {
				return { success: false, message: "userNotInTeam" };
			}
			if(member.isAdmin && !newPermissions.isAdmin && await this.countAdmins(trx, teamId) <= 1) {
				return LAST_ADMIN;
			}
			await trx
				.updateTable("TeamPermissions")
				.set(newPermissions)
				.where("teamPermissionId", "=", member.teamPermissionId)
				.execute();
			return { success: true };
		});
		if(result.success) {
			// The permissions are sent with the next sync
			await this.syncNotifier.refreshUser(userId!);
		}
		return result;
	}

	/**
	 * Returns the label and all entries of the team of [scope] (in the format of the sync response),
	 * so a new member can add them like a normal sync.
	 */
	async getJoinInfo(scope: UserScope): Promise<ServerResponse> {
		if(scope.teamId === null) {
			return NOT_IN_TEAM;
		}
		const team = await this.db
			.selectFrom("Teams")
			.select(["teamLabel"])
			.where("teamId", "=", scope.teamId)
			.executeTakeFirstOrThrow();
		const entries = await this.db
			.selectFrom("SyncEntry")
			.select(["payload", "tableName"])
			.where("teamId", "=", scope.teamId)
			// Only entries of tables that the user can read (also called again when the permissions changed)
			.where(visibleTo(scope))
			.orderBy("syncId")
			.execute();
		return {
			success: true,
			data: {
				teamId: scope.teamId,
				teamLabel: team.teamLabel,
				permissions: scope.permissions,
				updates: groupPayloads(entries),
				deletions: [],
			},
		};
	}

	/** Returns the label and the members of the team of [scope] (their permissions are only included for admins) */
	async getInfo(scope: UserScope): Promise<ServerResponse> {
		if(scope.teamId === null) {
			return NOT_IN_TEAM;
		}
		const isAdmin = isTeamAdmin(scope);
		const team = await this.db
			.selectFrom("Teams")
			.select(["teamLabel", "memberLimit"])
			.where("teamId", "=", scope.teamId)
			.executeTakeFirstOrThrow();
		const members = await this.db
			.selectFrom("TeamPermissions")
			.innerJoin("User", "User.userId", "TeamPermissions.userId")
			.select(["User.userId", "User.userLabel", ...TEAM_PERMISSION_COLUMNS])
			.where("TeamPermissions.teamId", "=", scope.teamId)
			.orderBy("TeamPermissions.teamPermissionId")
			.execute();
		const users = members.map(({ userId, userLabel, ...permissions }) =>
			isAdmin ? { userId, userLabel, permissions: toTeamPermissions(permissions) } : { userId, userLabel });
		return {
			success: true,
			data: {
				teamLabel: team.teamLabel,
				memberLimit: team.memberLimit,
				users,
			},
		};
	}

	/** Sets the label of the team of [scope] (admins only) */
	async setLabel(scope: UserScope, teamLabel?: string): Promise<ServerResponse> {
		if(!isTeamAdmin(scope)) {
			return NO_PERMISSION;
		}
		if(!teamLabel || teamLabel.length > MAX_LABEL_LENGTH) {
			return { success: false, message: "labelInvalid" };
		}
		await this.db.updateTable("Teams").set({ teamLabel: teamLabel }).where("teamId", "=", scope.teamId).execute();
		return { success: true };
	}

	/**
	 * Applies the team subscription of the RevenueCat app user id [purchaseId] (bought in [shop]) to the team of [scope]
	 * (admins only, see PaymentService.setTeamPurchaseId)
	 */
	async setPurchaseId(scope: UserScope, purchaseId?: unknown, shop?: unknown): Promise<ServerResponse> {
		if(!isTeamAdmin(scope)) {
			return NO_PERMISSION;
		}
		return this.paymentService.setTeamPurchaseId(scope.teamId!, scope.userId, purchaseId, shop);
	}
}
