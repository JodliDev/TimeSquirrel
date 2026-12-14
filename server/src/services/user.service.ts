import { Inject, Injectable, Logger } from "@nestjs/common";
import { ExpressionBuilder, Kysely } from "kysely";
import { SqliteError } from "better-sqlite3";
import { KyselyDatabase } from "../database/definitions";
import { ServerResponse } from "../ServerResponse";
import { randomBytes, randomInt } from "crypto";
import { getUserToken, hashSecret } from "../hash";
import { PaymentService } from "./payment.service";
import type { UserScope } from "../auth/scope";
import { TEAM_PERMISSION_COLUMNS, toTeamPermissions } from "../database/tables/TeamPermission";
import { DISABLE_REGISTRATIONS, IS_CLOUD } from "../environment";
import { Cron, CronExpression } from "@nestjs/schedule";
import { MailService } from "./mail.service";

export interface PaymentResponseData extends ServerResponse {
	data?: {
		demoExpiresDate: number,
		isDemo: boolean
	}
}
export type UserResponseData = PaymentResponseData & {
	data?: {
		userId: number;
		userToken: string;
	}
}
export type SessionResponse = UserResponseData & {
	data?: {
		token: string;
	}
}

export interface CalDavSessionEntry {
	sessionId: number;
	description: string;
	// Used as CalDAV password (the user name is the userId)
	token: string;
	expires: number;
}

/** A device that is connected to the sync of a user */
export interface DeviceSessionEntry {
	sessionId: number;
	description: string;
	lastSync: number | undefined | null;
	expires: number;
	isCurrent: boolean;
}

/** Device tokens are only stored as hash. CalDAV tokens are stored as is, so they can be shown to the user again */
export function storedToken(token: string, isCalDav: boolean): string {
	return isCalDav ? token : hashSecret(token);
}

const MAX_EMAIL_LENGTH = 254;

/** Only a basic check, since the address is never verified */
export function isValidEmail(email: string): boolean {
	return email.length <= MAX_EMAIL_LENGTH && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
}

/** Emails are stored in lower case, so that the unique index ignores the case */
export function normalizeEmail(email?: string): string {
	return typeof email === "string" ? email.trim().toLowerCase() : "";
}

/** Random user ids have at least 5 digits and fit into a signed 32 bit integer */
const MIN_USER_ID = 10_000;
const MAX_USER_ID = 2_147_483_647;
const MAX_USER_ID_ATTEMPTS = 10;

export const SessionStatus = {
	Valid: "valid",
	Invalid: "invalid",
	/** The session is valid, but the cloud sync was not paid for */
	PaymentExpired: "paymentExpired",
} as const;
export type SessionStatus = typeof SessionStatus[keyof typeof SessionStatus];

/** Result of {@link UserService.checkSession} */
export interface SessionInfo extends Pick<UserScope, "teamId" | "permissions"> {
	status: SessionStatus;
	/** See Session.purchaseIdVersion */
	purchaseIdVersion: number;
}

const INVALID_SESSION: SessionInfo = { status: SessionStatus.Invalid, teamId: null, permissions: null, purchaseIdVersion: 0 };

/** Maximum length of user labels */
const MAX_LABEL_LENGTH = 100;

const DAY_MS = 1000 * 60 * 60 * 24;

/** Days without payment after which users with an email address are warned that their account will be deleted */
const WARNING_DAYS = 60;
/** Days after the warning email after which the user is deleted */
const DELETION_AFTER_WARNING_DAYS = 30;
/** Days without payment after which users without an email address (who can not be warned) are deleted */
const DELETION_WITHOUT_EMAIL_DAYS = WARNING_DAYS + DELETION_AFTER_WARNING_DAYS;
/** Days after the end of the demo period after which demo users are deleted */
const DEMO_DELETION_DAYS = 14;

/** Users without any (device or CalDav) session */
function hasNoSession(eb: ExpressionBuilder<KyselyDatabase, "User">) {
	return eb.not(eb.exists(eb.selectFrom("Session").select("Session.sessionId").whereRef("Session.userId", "=", "User.userId")));
}

function isUniqueConstraintError(e: unknown): boolean {
	return e instanceof SqliteError && e.code === "SQLITE_CONSTRAINT_UNIQUE";
}

function isPrimaryKeyConstraintError(e: unknown): boolean {
	return e instanceof SqliteError && (e.code === "SQLITE_CONSTRAINT_PRIMARYKEY" || e.code === "SQLITE_CONSTRAINT_UNIQUE");
}

@Injectable()
export class UserService {
	@Inject("DATABASE_CONNECTION")
	private readonly db: Kysely<KyselyDatabase>;
	
	@Inject(PaymentService)
	private readonly paymentService: PaymentService;
	
	@Inject(MailService)
	private readonly mailService: MailService;
	
	private readonly logger = new Logger(UserService.name);
	
	constructor(
		db: Kysely<KyselyDatabase>,
		paymentService: PaymentService,
		mailService: MailService,
	) {
		this.db = db;
		this.paymentService = paymentService;
		this.mailService = mailService;
	}
	
	getNewExpiry(): number {
		const expires = new Date();
		expires.setMonth(expires.getMonth() + 6);
		return expires.getTime();
	}
	/**
	 * Checks if a valid session exists and loads the team of its user. Expired sessions are deleted.
	 * @param userId id of the user that should be checked. Session will be rejected if undefined
	 * @param token token string of the session. Session will be rejected if undefined
	 * @param isCalDav Whether the session has to be a CalDav session (CalDav sessions cannot be used for anything else).
	 * @param clientVersion Version of the client app that sent the request. Saved in the session if it changed.
	 */
	async checkSession(userId?: number, token?: string, isCalDav: boolean = false, clientVersion?: string): Promise<SessionInfo> {
		if(!userId || !token) {
			return INVALID_SESSION;
		}
		
		const session = await this.db
			.selectFrom("Session")
			.leftJoin("TeamPermissions", "TeamPermissions.userId", "Session.userId")
			.select([
				"Session.sessionId",
				"Session.expires",
				"Session.paymentExpired",
				"Session.hasTeamPayment",
				"Session.clientVersion",
				"Session.purchaseIdVersion",
				"TeamPermissions.teamId",
				...TEAM_PERMISSION_COLUMNS,
			])
			.where("Session.userId", "=", userId)
			.where("Session.token", "=", storedToken(token, isCalDav))
			.where("Session.isCalDav", "=", isCalDav)
			.executeTakeFirst();
		
		const now = Date.now();
		
		if(session && session.expires > now) {
			const teamId = session.teamId ?? null;
			const team = {
				teamId,
				permissions: teamId === null ? null : toTeamPermissions(session),
				purchaseIdVersion: session.purchaseIdVersion,
			};
			if(session.paymentExpired && !session.hasTeamPayment) {
				return { status: SessionStatus.PaymentExpired, ...team };
			}
			if(isCalDav) {
				await this.db
					.updateTable("Session")
					.set({
						lastSync: now,
						expires: this.getNewExpiry(),
						clientVersion: clientVersion ?? "error"
					})
					.where("userId", "=", userId)
					.where("token", "=", storedToken(token!, true))
					.execute();
			}
			return { status: SessionStatus.Valid, ...team };
		}
		else {
			if(session) {
				await this.db.deleteFrom("Session")
					.where("sessionId", "=", session.sessionId)
					.execute();
			}
			return INVALID_SESSION;
		}
	}
	
	async createSession(userId: number, description: string | undefined, isCalDav: boolean): Promise<CalDavSessionEntry> {
		const token = randomBytes(32).toString("hex");
		const expires = this.getNewExpiry();
		const result = await this.db
			.insertInto("Session")
			.values({
				userId,
				token: storedToken(token, isCalDav),
				expires,
				description: description || "",
				isCalDav,
				paymentExpired: await this.paymentService.isPaymentExpired(userId),
				hasTeamPayment: await this.paymentService.hasTeamPayment(userId),
			})
			.executeTakeFirst();
		// The user is active again, so they are warned again before they would be deleted (see deleteExpiredSessions)
		await this.db
			.updateTable("User")
			.set({ warningEmailSent: null })
			.where("userId", "=", userId)
			.where("warningEmailSent", "is not", null)
			.execute();
		
		return {
			sessionId: Number(result.insertId),
			description: description || "",
			token,
			expires,
		};
	}
	
	/**
	 * Returns all CalDAV sessions of [userId].
	 */
	async listCalDavSessions(userId: number): Promise<ServerResponse> {
		const sessions: CalDavSessionEntry[] = await this.db
			.selectFrom("Session")
			.select(["sessionId", "description", "token", "expires"])
			.where("userId", "=", userId)
			.where("isCalDav", "=", true)
			.where("expires", ">", Date.now())
			.orderBy("sessionId")
			.execute();
		return { success: true, data: sessions };
	}
	
	/**
	 * Creates a new CalDAV session for [userId].
	 */
	async createCalDavSession(userId: number, description?: string): Promise<ServerResponse> {
		return { success: true, data: await this.createSession(userId, description, true) };
	}
	
	/**
	 * Returns all device (non CalDAV) sessions of [userId].
	 */
	async listDeviceSessions(userId: number, token: string): Promise<ServerResponse> {
		const currentToken = storedToken(token, false);
		const sessions: DeviceSessionEntry[] = await this.db
			.selectFrom("Session")
			.select((eb) => [
				"sessionId",
				"description",
				"lastSync",
				"expires",
				eb.case().when("token", "=", currentToken).then(true).else(false).end().as("isCurrent")
			])
			.where("userId", "=", userId)
			.where("isCalDav", "=", false)
			.where("expires", ">", Date.now())
			.orderBy("sessionId")
			.execute();
		return { success: true, data: sessions };
	}
	
	/**
	 * Deletes the session [sessionId] of [userId] (a CalDAV session if [isCalDav] is true, otherwise a device session).
	 */
	async deleteSession(userId: number, sessionId: number | undefined, isCalDav: boolean): Promise<ServerResponse> {
		if(!sessionId) {
			return { success: false, message: "sessionIdRequired" };
		}
		await this.db
			.deleteFrom("Session")
			.where("sessionId", "=", sessionId)
			.where("userId", "=", userId)
			.where("isCalDav", "=", isCalDav)
			.execute();
		return { success: true };
	}
	
	/** Deletes the (non CalDAV) session of [token], e.g. when a device disconnects from the sync */
	async deleteCurrentSession(userId: number, token: string): Promise<ServerResponse> {
		await this.db
			.deleteFrom("Session")
			.where("userId", "=", userId)
			.where("token", "=", storedToken(token, false))
			.where("isCalDav", "=", false)
			.execute();
		return { success: true };
	}
	
	/**
	 * Stores the (optional) [email] of [userId]. An empty [email] removes the stored address.
	 */
	async saveEmail(userId: number, email?: string): Promise<ServerResponse> {
		const normalizedEmail = normalizeEmail(email);
		if(normalizedEmail && !isValidEmail(normalizedEmail)) {
			return { success: false, message: "emailInvalid" };
		}
		try {
			await this.db
				.updateTable("User")
				.set({ email: normalizedEmail || null })
				.where("userId", "=", userId)
				.execute();
		}
		catch(e) {
			if(isUniqueConstraintError(e)) {
				return { success: false, message: "emailAlreadyExists" };
			}
			throw e;
		}
		return { success: true };
	}
	
	/** Sets the label of [userId] that is shown to other team members */
	async setUserLabel(userId: number, userLabel?: string): Promise<ServerResponse> {
		if(!userLabel || userLabel.length > MAX_LABEL_LENGTH) {
			return { success: false, message: "labelInvalid" };
		}
		await this.db.updateTable("User").set({ userLabel: userLabel }).where("userId", "=", userId).execute();
		return { success: true };
	}
	
	/**
	 * Creates a user without credentials and a session for it. Further devices can only be added via join codes.
	 */
	async createUser(description?: string): Promise<SessionResponse> {
		if(DISABLE_REGISTRATIONS) {
			return { success: false, message: "errorDisabled" };
		}
		for(let attempt = 1; attempt < MAX_USER_ID_ATTEMPTS; ++attempt) {
			const userId = randomInt(MIN_USER_ID, MAX_USER_ID + 1);
			const userPassword = randomBytes(16).toString("hex");
			try {
				const paymentValues = this.paymentService.newUserValues();
				await this.db
					.insertInto("User")
					.values({ userId, userPassword, ...paymentValues })
					.execute();
				
				const { token } = await this.createSession(userId, description, false);
				return { success: true, data: { userId, userToken: getUserToken(userPassword), demoExpiresDate: paymentValues.paymentExpiresDate ?? 0, isDemo: IS_CLOUD, token } };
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
	 * Sends an email to users without session that did not pay for {@link WARNING_DAYS} days, that their account will
	 * be deleted in {@link DELETION_AFTER_WARNING_DAYS} days. Each user is warned once (until they pay or connect a device
	 * again, see {@link User.warningEmailSent}). The warning is saved even if the email could not be sent, so accounts with
	 * a wrong email address are deleted as well.
	 */
	private async warnInactiveUsers(now: number): Promise<void> {
		const users = await this.db
			.selectFrom("User")
			.select(["userId", "email"])
			.where("email", "is not", null)
			.where("isDemo", "=", false)
			.where("noPaymentSince", ">", 0)
			.where("noPaymentSince", "<", now - WARNING_DAYS * DAY_MS)
			.where("warningEmailSent", "is", null)
			.where(hasNoSession)
			.execute();
		
		const deletionDate = new Date(now + DELETION_AFTER_WARNING_DAYS * DAY_MS).toISOString().slice(0, 10);
		for(const { userId, email } of users) {
			try {
				await this.mailService.send(
					email!,
					"Your TimeSquirrel sync account will be deleted",
					`Your TimeSquirrel sync account (user ID ${userId}) has had no connected device for a long time. `
						+ `It will be deleted on ${deletionDate}, together with all data that is synced to the server.\n\n`
						+ "To keep your sync account, connect a device to it before then: in the sync settings of the TimeSquirrel app, "
						+ `choose "Join existing" and "Via email", and enter this email address.\n\n`
						+ "Deleting the sync account does not affect the data that is stored on your devices. "
						+ "If you do not want to keep the sync account, or want to just create a new pne, you can ignore this email.",
				);
			}
			catch(e) {
				this.logger.error(`Could not send the deletion warning to user ${userId}: ${e}`);
			}
			await this.db
				.updateTable("User")
				.set({ warningEmailSent: now })
				.where("userId", "=", userId)
				.execute();
		}
	}
	
	/**
	 * Deletes users without session that did not pay.
	 * Then deletes teams without members, and the personal entries and deletions of deleted users
	 * (the team entries of deleted users are kept for their team, with userId null).
	 */
	private async deleteInactiveUsers(now: number): Promise<void> {
		await this.db.transaction().execute(async (trx) => {
			const deletedUsers = await trx
				.deleteFrom("User")
				.where(hasNoSession)
				.where("noPaymentSince", ">", 0)
				.where((eb) => eb.or([
					eb.and([
						eb("isDemo", "=", false),
						eb.or([
							eb("warningEmailSent", "<", now - DELETION_AFTER_WARNING_DAYS * DAY_MS),
							eb.and([
								eb("email", "is", null),
								eb("noPaymentSince", "<", now - DELETION_WITHOUT_EMAIL_DAYS * DAY_MS),
							]),
						]),
					]),
					eb.and([
						eb("isDemo", "=", true),
						eb("noPaymentSince", "<", now - DEMO_DELETION_DAYS * DAY_MS),
					]),
				]))
				.executeTakeFirst();
			// Members are removed by the foreign key of TeamPermissions
			const deletedTeams = await trx
				.deleteFrom("Teams")
				.where((eb) =>
					eb.not(eb.exists(eb.selectFrom("TeamPermissions")
						.select("TeamPermissions.teamPermissionId")
						.whereRef("TeamPermissions.teamId", "=", "Teams.teamId"))))
				.executeTakeFirst();
			// The userId of entries and deletions of deleted users was set to null by their foreign keys
			await trx.deleteFrom("SyncEntry").where("userId", "is", null).where("teamId", "is", null).execute();
			await trx.deleteFrom("Deletion").where("userId", "is", null).where("teamId", "is", null).execute();
			
			const userCount = Number(deletedUsers.numDeletedRows);
			const teamCount = Number(deletedTeams.numDeletedRows);
			if(userCount || teamCount) {
				this.logger.log(`Deleted ${userCount} inactive users and ${teamCount} teams without members`);
			}
		});
	}
	
	/**
	 * Removes all expired sessions. Then deletes users that have no session anymore and did not pay
	 * (see {@link warnInactiveUsers} and {@link deleteInactiveUsers}).
	 */
	@Cron(CronExpression.EVERY_DAY_AT_MIDNIGHT)
	async deleteExpiredSessions(now: number = Date.now()): Promise<void> {
		await this.db
			.deleteFrom("Session")
			.where("expires", "<", now)
			.execute();
		await this.warnInactiveUsers(now);
		await this.deleteInactiveUsers(now);
	}
}
