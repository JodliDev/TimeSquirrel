import { Inject, Injectable, Logger } from "@nestjs/common";
import { ExpressionBuilder, Kysely } from "kysely";
import { SqliteError } from "better-sqlite3";
import { KyselyDatabase } from "../database/definitions";
import { ServerResponse } from "../ServerResponse";
import { randomInt } from "crypto";
import { PaymentResponseData, PaymentService } from "./payment.service";
import { DISABLE_REGISTRATIONS, IS_CLOUD } from "../environment";
import { Cron, CronExpression } from "@nestjs/schedule";
import { MailService } from "./mail.service";
import { SessionService } from "./session.service";

export type UserResponse = PaymentResponseData & {
	data?: {
		userId: number;
		userLabel: string,
		token: string;
	}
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
	
	@Inject(SessionService)
	private readonly sessionService: SessionService;
	
	private readonly logger = new Logger(UserService.name);
	
	constructor(
		db: Kysely<KyselyDatabase>,
		paymentService: PaymentService,
		mailService: MailService,
		sessionService: SessionService,
	) {
		this.db = db;
		this.paymentService = paymentService;
		this.mailService = mailService;
		this.sessionService = sessionService;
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
	async createUser(description?: string): Promise<UserResponse> {
		if(DISABLE_REGISTRATIONS) {
			return { success: false, message: "errorDisabled" };
		}
		for(let attempt = 1; attempt < MAX_USER_ID_ATTEMPTS; ++attempt) {
			const userId = randomInt(MIN_USER_ID, MAX_USER_ID + 1);
			try {
				const paymentValues = this.paymentService.newUserValues();
				await this.db
					.insertInto("User")
					.values({ userId, ...paymentValues })
					.execute();
				
				const { token } = await this.sessionService.createSession(userId, description, false);
				return {
					success: true,
					data: {
						userId,
						userLabel: "",
						demoExpiresDate: paymentValues.paymentExpiresDate ?? 0,
						isDemo: IS_CLOUD,
						token
					}
				};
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
