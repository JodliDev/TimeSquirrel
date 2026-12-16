import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { createSyncApp } from "./sync-app";
import { PROJECT_TABLE, TIMEBLOCK_TABLE } from "../src/services/sync.service";
import { UserService } from "../src/services/user.service";
import { SessionService } from "../src/services/session.service";

const DAY_MS = 24 * 60 * 60 * 1000;
const NOW = new Date(2026, 11, 13, 0, 0).getTime();

interface Member {
	userId: number;
	token: string;
}

function project(syncIdHash: string, values: Record<string, unknown> = {}) {
	return { syncIdHash, lastChange: 1000, name: syncIdHash, color: 0, ...values };
}

function timeblock(syncIdHash: string, projectId: string, values: Record<string, unknown> = {}) {
	return {
		syncIdHash,
		lastChange: 1000,
		description: syncIdHash,
		date: "2026-11-09",
		startTime: "09:00",
		endTime: "10:00",
		recurrence: "none",
		endRecurrence: null,
		projectId,
		overrideFor: null,
		exceptionDates: [],
		...values,
	};
}

describe("Deletion of inactive users (e2e)", () => {
	const sentEmails: { to: string; subject: string; text: string }[] = [];
	let failEmails = false;
	const syncApp = createSyncApp({
		send: async (to: string, subject: string, text: string) => {
			if(failEmails) {
				throw new Error("SMTP error");
			}
			sentEmails.push({ to, subject, text });
		},
	});
	const post = (path: string, body: object, expectedStatus?: number) => syncApp.post(path, body, expectedStatus);

	beforeEach(async () => {
		sentEmails.length = 0;
		failEmails = false;
		await syncApp.init();
	});

	afterEach(async () => {
		await syncApp.close();
	});

	/** Runs the daily job at {@link NOW} */
	async function runDailyJob() {
		await syncApp.module.get(UserService).deleteExpiredSessions(NOW);
	}

	/** Creates a user with the [values] of User, whose sessions expired (unless [keepSession]) */
	async function createUser(values: { email?: string | null; isDemo?: boolean; noPaymentSince?: number; warningEmailSent?: number | null }, keepSession: boolean = false): Promise<Member> {
		const { userId, token } = await syncApp.createUser();
		if(Object.keys(values).length) {
			await syncApp.db.updateTable("User").set(values).where("userId", "=", userId).execute();
		}
		if(!keepSession) {
			await syncApp.db.updateTable("Session").set({ expires: NOW - 1 }).where("userId", "=", userId).execute();
		}
		return { userId, token };
	}

	async function loadUser(userId: number) {
		return syncApp.db.selectFrom("User").selectAll().where("userId", "=", userId).executeTakeFirst();
	}

	async function sync(member: Member, updates: Record<string, unknown[]> = {}, deletions: unknown[] = []) {
		const res = await post("/api/sync", { ...member, cursor: 0, updates, deletions });
		expect(res.success).toBe(true);
		return res.data;
	}

	describe("Warning", () => {
		it("warns users without session that did not pay for 2 months, once", async () => {
			const warned = await createUser({ email: "warned@example.com", isDemo: false, noPaymentSince: NOW - 61 * DAY_MS });
			await createUser({ email: "recent@example.com", isDemo: false, noPaymentSince: NOW - 59 * DAY_MS });
			await createUser({ email: "active@example.com", isDemo: false, noPaymentSince: NOW - 5 * DAY_MS }, true);
			await createUser({ email: "paid@example.com", isDemo: false, noPaymentSince: 0 });
			await createUser({ email: "demo@example.com", isDemo: true, noPaymentSince: NOW - 5 * DAY_MS });

			await runDailyJob();

			expect(sentEmails.map(email => email.to)).toEqual(["warned@example.com"]);
			const { subject, text } = sentEmails[0];
			expect(subject).toBe("Your TimeSquirrel sync account will be deleted");
			expect(text).toContain(`user ID ${warned.userId}`);
			// The date (in UTC) one month after the warning
			expect(text).toContain(`on ${new Date(NOW + 30 * DAY_MS).toISOString().slice(0, 10)}`);
			expect((await loadUser(warned.userId))?.warningEmailSent).toBe(NOW);

			// Not warned again
			await runDailyJob();
			expect(sentEmails).toHaveLength(1);
		});

		it("saves the warning even if the email could not be sent", async () => {
			failEmails = true;
			const user = await createUser({ email: "wrong@example.com", isDemo: false, noPaymentSince: NOW - 90 * DAY_MS });

			await runDailyJob();

			expect((await loadUser(user.userId))?.warningEmailSent).toBe(NOW);
		});

		it("warns again after a device was connected", async () => {
			const user = await createUser({ email: "back@example.com", isDemo: false, noPaymentSince: NOW - 90 * DAY_MS, warningEmailSent: NOW - 10 * DAY_MS });

			await syncApp.module.get(SessionService).createSession(user.userId, "new device", false);

			expect((await loadUser(user.userId))?.warningEmailSent).toBeNull();
		});
	});

	describe("Deletion", () => {
		it("deletes warned users one month after the warning", async () => {
			const deleted = await createUser({ email: "a@example.com", isDemo: false, noPaymentSince: NOW - 91 * DAY_MS, warningEmailSent: NOW - 31 * DAY_MS });
			const notYet = await createUser({ email: "b@example.com", isDemo: false, noPaymentSince: NOW - 360 * DAY_MS, warningEmailSent: NOW - 29 * DAY_MS });

			await runDailyJob();

			expect(await loadUser(deleted.userId)).toBeUndefined();
			expect(await loadUser(notYet.userId)).toBeDefined();
		});

		it("does not delete users together with their warning, even if they did not pay for longer", async () => {
			const user = await createUser({ email: "late@example.com", isDemo: false, noPaymentSince: NOW - 240 * DAY_MS });

			await runDailyJob();

			expect(sentEmails).toHaveLength(1);
			expect(await loadUser(user.userId)).toBeDefined();
		});

		it("deletes users without email address that did not pay for 3 months", async () => {
			const deleted = await createUser({ email: null, isDemo: false, noPaymentSince: NOW - 91 * DAY_MS });
			const notYet = await createUser({ email: null, isDemo: false, noPaymentSince: NOW - 89 * DAY_MS });

			await runDailyJob();

			expect(await loadUser(deleted.userId)).toBeUndefined();
			expect(await loadUser(notYet.userId)).toBeDefined();
		});

		it("deletes demo users 2 weeks after their demo ended", async () => {
			const deleted = await createUser({ email: "demo@example.com", isDemo: true, noPaymentSince: NOW - 15 * DAY_MS });
			const notYet = await createUser({ isDemo: true, noPaymentSince: NOW - 13 * DAY_MS });
			const withSession = await createUser({ isDemo: true, noPaymentSince: NOW - 100 * DAY_MS }, true);

			await runDailyJob();

			expect(await loadUser(deleted.userId)).toBeUndefined();
			expect(await loadUser(notYet.userId)).toBeDefined();
			expect(await loadUser(withSession.userId)).toBeDefined();
			expect(sentEmails).toHaveLength(0);
		});

		it("keeps users whose payment was never checked (e.g. on self-hosted servers)", async () => {
			const demo = await createUser({ isDemo: true, noPaymentSince: 0 });
			const paid = await createUser({ email: null, isDemo: false, noPaymentSince: 0 });

			await runDailyJob();

			expect(await loadUser(demo.userId)).toBeDefined();
			expect(await loadUser(paid.userId)).toBeDefined();
		});

		it("deletes the personal data, and keeps the team entries for the team without owner", async () => {
			const admin = await createUser({}, true);
			const member = await createUser({}, true);
			const { teamId } = (await post("/api/team/createTeam", { ...admin, teamLabel: "Team" })).data;
			const { joinCode } = (await post("/api/team/request", member)).data;
			expect((await post("/api/team/search", { ...admin, joinCode })).success).toBe(true);
			expect((await post("/api/team/approve", { ...admin, joinCode })).success).toBe(true);
			const permissions = { isAdmin: false, readTimeblocks: true, createTimeblocks: true, createProjects: true };
			expect((await post("/api/team/setPermission", { ...admin, targetUserId: member.userId, permissions })).success).toBe(true);

			await sync(member, {
				[PROJECT_TABLE]: [project("personal"), project("team", { isTeam: true })],
				[TIMEBLOCK_TABLE]: [timeblock("personalBlock", "personal"), timeblock("teamBlock", "team", { isTeam: true }), timeblock("removedTeamBlock", "team", { isTeam: true })],
			});
			await sync(member, {}, [
				{ syncIdHash: "personal", table: PROJECT_TABLE, deleteDate: 2000 },
				{ syncIdHash: "removedTeamBlock", table: TIMEBLOCK_TABLE, deleteDate: 2000 },
			]);

			await syncApp.db.updateTable("User").set({ isDemo: true, noPaymentSince: NOW - 15 * DAY_MS }).where("userId", "=", member.userId).execute();
			await syncApp.db.deleteFrom("Session").where("userId", "=", member.userId).execute();
			await runDailyJob();

			expect(await loadUser(member.userId)).toBeUndefined();
			const entries = await syncApp.db.selectFrom("SyncEntry").select(["syncIdHash", "userId", "teamId"]).orderBy("syncIdHash").execute();
			expect(entries).toEqual([
				{ syncIdHash: "team", userId: null, teamId },
				{ syncIdHash: "teamBlock", userId: null, teamId },
			]);
			const deletions = await syncApp.db.selectFrom("Deletion").select(["syncIdHash", "userId", "teamId"]).execute();
			expect(deletions).toEqual([{ syncIdHash: "removedTeamBlock", userId: null, teamId }]);
			expect(await syncApp.db.selectFrom("TeamPermissions").select("userId").execute()).toEqual([{ userId: admin.userId }]);
		});

		it("deletes teams without members", async () => {
			const admin = await createUser({}, true);
			const { teamId } = (await post("/api/team/createTeam", { ...admin, teamLabel: "Team" })).data;
			await sync(admin, { [PROJECT_TABLE]: [project("team", { isTeam: true })] });

			await syncApp.db.updateTable("User").set({ email: null, isDemo: false, noPaymentSince: NOW - 120 * DAY_MS }).where("userId", "=", admin.userId).execute();
			await syncApp.db.deleteFrom("Session").where("userId", "=", admin.userId).execute();
			await runDailyJob();

			expect(await syncApp.db.selectFrom("Teams").select("teamId").where("teamId", "=", teamId).execute()).toEqual([]);
			expect(await syncApp.db.selectFrom("SyncEntry").select("syncId").execute()).toEqual([]);
		});
	});
});
