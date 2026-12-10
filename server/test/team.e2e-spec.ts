import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import request from "supertest";
import { createSyncApp } from "./sync-app";
import { PROJECT_TABLE, RECORDINGS_TABLE, TIMEBLOCK_TABLE } from "../src/sync.service";
import { JoinService, TEAM_JOIN_REQUEST_LIFETIME_MS } from "../src/join.service";
import { PaymentService } from "../src/payment.service";
import { hashSecret } from "../src/hash";

const DAY_MS = 24 * 60 * 60 * 1000;
const TEAM_ENTITLEMENT = "team";
const ADMIN = { isAdmin: true, canWrite: false };
const WRITE = { isAdmin: false, canWrite: true };
const NONE = { isAdmin: false, canWrite: false };

interface Member {
	userId: number;
	token: string;
}

function project(syncIdHash: string, values: Record<string, unknown> = {}) {
	return { syncIdHash, lastChange: 1000, name: syncIdHash, color: 0, ...values };
}

/** Entries of team projects are marked with isTeam by the client */
function teamTimeblock(syncIdHash: string, projectId: string, values: Record<string, unknown> = {}) {
	return timeblock(syncIdHash, projectId, { isTeam: true, ...values });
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

describe("Teams (e2e)", () => {
	const syncApp = createSyncApp();
	const post = (path: string, body: object, expectedStatus?: number) => syncApp.post(path, body, expectedStatus);

	async function createMember(label: string): Promise<Member> {
		const { userId, token } = await syncApp.createUser();
		expect((await post("/api/setUserLabel", { userId, token, userLabel: label })).success).toBe(true);
		return { userId, token };
	}

	async function createTeam(admin: Member, teamLabel: string = "Team"): Promise<number> {
		const res = await post("/api/team/createTeam", { ...admin, teamLabel });
		expect(res.success).toBe(true);
		return res.data.teamId;
	}

	/** Lets [member] join the team of [admin] via a team join request */
	async function join(admin: Member, member: Member) {
		const { joinSecret, joinCode } = (await post("/api/team/request", member)).data;
		expect((await post("/api/team/search", { ...admin, joinCode })).success).toBe(true);
		expect((await post("/api/team/approve", { ...admin, joinCode })).success).toBe(true);
		const res = await post("/api/team/accept", { ...member, joinSecret });
		expect(res.success).toBe(true);
		return res.data;
	}

	async function sync(member: Member, updates: Record<string, unknown[]> = {}, deletions: unknown[] = [], lastSync: number = 0) {
		const res = await post("/api/sync", { ...member, lastSync, updates, deletions });
		expect(res.success).toBe(true);
		return res.data;
	}

	/** Parsed payloads of [table] that [member] receives in a full sync */
	async function pull(member: Member, table: string): Promise<Record<string, unknown>[]> {
		const data = await sync(member);
		return (data.updates[table] as string[]).map((payload) => JSON.parse(payload));
	}

	async function entry(syncIdHash: string) {
		return syncApp.db.selectFrom("SyncEntry").selectAll().where("syncIdHash", "=", syncIdHash).execute();
	}
	
	/** Expects [response] to refuse a change of [syncIdHash] and to contain the stored entry like a sync response */
	async function expectRefused(response: { success: boolean; message: string; data: Record<string, unknown> }, table: string, syncIdHash: string) {
		const stored = (await entry(syncIdHash))[0];
		expect(response).toEqual({
			success: false,
			message: "errorNoEntryPermission",
			data: { syncIdHash, updates: expect.objectContaining({ [table]: [stored.payload] }), deletions: [] },
		});
	}

	beforeEach(async () => {
		await syncApp.init();
	});

	afterEach(async () => {
		await syncApp.close();
		vi.unstubAllEnvs();
		vi.unstubAllGlobals();
	});

	describe("membership", () => {
		it("creates a team with the creator as admin", async () => {
			const admin = await createMember("Alice");
			const teamId = await createTeam(admin, "Squirrels");

			const info = await post("/api/team/getInfo", admin);
			expect(info.data).toEqual({ teamLabel: "Squirrels", users: [{ userId: admin.userId, userLabel: "Alice", permissions: ADMIN }] });
			expect((await sync(admin)).teamId).toBe(teamId);
			expect((await sync(admin)).permissions).toEqual(ADMIN);
			expect((await post("/api/team/createTeam", { ...admin, teamLabel: "Other" })).message).toBe("alreadyInTeam");
		});

		it("lets users join a team via a team join request", async () => {
			const admin = await createMember("Alice");
			const member = await createMember("Bob");
			const teamId = await createTeam(admin, "Squirrels");

			const { joinSecret, joinCode } = (await post("/api/team/request", member)).data;
			expect((await post("/api/team/status", { ...member, joinSecret })).data).toEqual({ approved: false });

			const search = await post("/api/team/search", { ...admin, joinCode });
			expect(search.data).toEqual({ newDescription: "Bob" });
			expect((await post("/api/team/approve", { ...admin, joinCode, existingDescription: "ignored" })).success).toBe(true);
			expect((await post("/api/team/status", { ...member, joinSecret })).data).toEqual({ approved: true, existingDescription: "Squirrels" });

			// Only the requesting user can accept the request
			const other = await createMember("Eve");
			expect((await post("/api/team/accept", { ...other, joinSecret })).message).toBe("joinCodeExpired");

			expect((await post("/api/team/accept", { ...member, joinSecret })).data).toEqual({ teamId, teamLabel: "Squirrels" });
			const info = await post("/api/team/getInfo", member);
			// Permissions are only shown to admins
			expect(info.data.users).toEqual([{ userId: admin.userId, userLabel: "Alice" }, { userId: member.userId, userLabel: "Bob" }]);
			expect((await post("/api/team/request", member)).message).toBe("alreadyInTeam");
		});

		it("only lets admins search and approve team requests", async () => {
			const admin = await createMember("Alice");
			const member = await createMember("Bob");
			await createTeam(admin);
			await join(admin, member);

			const newcomer = await createMember("Carol");
			const { joinCode } = (await post("/api/team/request", newcomer)).data;
			expect((await post("/api/team/search", { ...member, joinCode })).message).toBe("errorNoPermission");
			const outsider = await createMember("Eve");
			expect((await post("/api/team/search", { ...outsider, joinCode })).message).toBe("errorNoPermission");
			expect((await post("/api/team/approve", { ...member, joinCode })).message).toBe("errorNoPermission");
		});

		it("keeps team requests apart from device join requests", async () => {
			const admin = await createMember("Alice");
			const member = await createMember("Bob");
			await createTeam(admin);

			const { joinCode: teamCode } = (await post("/api/team/request", member)).data;
			expect((await post("/api/join/search", { ...admin, joinCode: teamCode })).message).toBe("joinCodeInvalid");

			const { joinCode: deviceCode } = await syncApp.requestJoin();
			expect((await post("/api/team/search", { ...admin, joinCode: deviceCode })).message).toBe("joinCodeInvalid");
		});

		it("keeps team requests valid for a week", async () => {
			const admin = await createMember("Alice");
			const member = await createMember("Bob");
			await createTeam(admin);
			const { joinSecret, joinCode } = (await post("/api/team/request", member)).data;

			await syncApp.db.updateTable("JoinRequests").set({ codeDate: Date.now() - 6 * DAY_MS }).execute();
			await syncApp.module.get(JoinService).deleteExpiredJoinRequests();
			expect((await post("/api/team/status", { ...member, joinSecret })).success).toBe(true);

			await syncApp.db.updateTable("JoinRequests").set({ codeDate: Date.now() - TEAM_JOIN_REQUEST_LIFETIME_MS - 1000 }).execute();
			expect((await post("/api/team/search", { ...admin, joinCode })).message).toBe("joinCodeInvalid");
			await syncApp.module.get(JoinService).deleteExpiredJoinRequests();
			expect(await syncApp.db.selectFrom("JoinRequests").selectAll().execute()).toEqual([]);
		});

		it("refuses to create a team while a team request is pending", async () => {
			const member = await createMember("Bob");
			const { joinSecret } = (await post("/api/team/request", member)).data;
			expect((await post("/api/team/createTeam", { ...member, teamLabel: "Team" })).message).toBe("pendingTeamRequest");

			await post("/api/team/reject", { ...member, joinSecret });
			expect((await post("/api/team/createTeam", { ...member, teamLabel: "Team" })).success).toBe(true);
		});

		it("does not let the last admin leave or be demoted while others are in the team", async () => {
			const admin = await createMember("Alice");
			const member = await createMember("Bob");
			await createTeam(admin);
			await join(admin, member);

			expect((await post("/api/team/leaveTeam", admin)).message).toBe("lastAdmin");
			expect((await post("/api/team/setPermission", { ...admin, targetUserId: admin.userId, permissions: {} })).message).toBe("lastAdmin");
			expect((await post("/api/team/setPermission", { ...member, targetUserId: member.userId, permissions: ADMIN })).message).toBe("errorNoPermission");

			for(const permissions of [undefined, null, "admin", [true], { isOwner: true }, { isAdmin: "true" }]) {
				expect((await post("/api/team/setPermission", { ...admin, targetUserId: member.userId, permissions })).message).toBe("permissionInvalid");
			}
			expect((await sync(member)).permissions).toEqual(NONE);
			expect((await post("/api/team/setPermission", { ...admin, targetUserId: member.userId, permissions: { isAdmin: true } })).success).toBe(true);
			expect((await post("/api/team/leaveTeam", admin)).success).toBe(true);
			expect((await sync(admin)).teamId).toBeNull();
			expect((await sync(member)).permissions).toEqual(ADMIN);
		});

		it("lets admins remove users and change the team label", async () => {
			const admin = await createMember("Alice");
			const member = await createMember("Bob");
			await createTeam(admin);
			await join(admin, member);

			expect((await post("/api/team/setLabel", { ...member, teamLabel: "Mine" })).message).toBe("errorNoPermission");
			expect((await post("/api/team/removeUser", { ...member, targetUserId: admin.userId })).message).toBe("errorNoPermission");
			expect((await post("/api/team/setLabel", { ...admin, teamLabel: "Renamed" })).success).toBe(true);
			expect((await post("/api/team/removeUser", { ...admin, targetUserId: member.userId })).success).toBe(true);

			expect((await sync(member)).teamId).toBeNull();
			expect((await post("/api/team/getInfo", member)).message).toBe("notInTeam");
			expect((await post("/api/team/getInfo", admin)).data).toEqual({
				teamLabel: "Renamed",
				users: [{ userId: admin.userId, userLabel: "Alice", permissions: ADMIN }],
			});
		});

		it("deletes the team and its entries when the last member leaves", async () => {
			const admin = await createMember("Alice");
			const teamId = await createTeam(admin);
			await sync(admin, { [PROJECT_TABLE]: [project("team", { isTeam: true }), project("own")] });

			expect((await post("/api/team/leaveTeam", admin)).success).toBe(true);
			expect(await syncApp.db.selectFrom("Teams").selectAll().where("teamId", "=", teamId).execute()).toEqual([]);
			expect(await entry("team")).toEqual([]);
			expect(await entry("own")).toHaveLength(1);
		});
	});

	describe("sync", () => {
		let admin: Member;
		let member: Member;
		let teamId: number;

		beforeEach(async () => {
			admin = await createMember("Alice");
			member = await createMember("Bob");
			teamId = await createTeam(admin);
			await join(admin, member);
		});

		it("shares team projects and their entries with all members, but not personal entries", async () => {
			await sync(admin, {
				[PROJECT_TABLE]: [project("team", { isTeam: true }), project("own")],
				[TIMEBLOCK_TABLE]: [teamTimeblock("teamBlock", "team"), timeblock("ownBlock", "own")],
			});
			await sync(member, { [TIMEBLOCK_TABLE]: [teamTimeblock("memberBlock", "team")] });

			expect((await entry("teamBlock"))[0].teamId).toBe(teamId);
			expect((await entry("memberBlock"))[0].teamId).toBe(teamId);
			expect((await entry("ownBlock"))[0].teamId).toBeNull();

			const memberProjects = await pull(member, PROJECT_TABLE);
			expect(memberProjects.map((p) => p.syncIdHash)).toEqual(["team"]);
			// The server adds the creator
			expect(memberProjects[0].userId).toBe(admin.userId);
			expect((await pull(member, TIMEBLOCK_TABLE)).map((t) => [t.syncIdHash, t.userId]))
				.toEqual([["teamBlock", admin.userId], ["memberBlock", member.userId]]);
			expect((await pull(admin, TIMEBLOCK_TABLE)).map((t) => t.syncIdHash).sort()).toEqual(["memberBlock", "ownBlock", "teamBlock"]);
		});

		it("returns all team entries via getJoinInfo", async () => {
			await sync(admin, {
				[PROJECT_TABLE]: [project("team", { isTeam: true }), project("own")],
				[TIMEBLOCK_TABLE]: [teamTimeblock("teamBlock", "team")],
			});
			const info = (await post("/api/team/getJoinInfo", member)).data;
			const team = await syncApp.db.selectFrom("Teams").select("teamToken").executeTakeFirstOrThrow();
			expect(info.teamToken).toBe(team.teamToken);
			expect(info.teamId).toBe(teamId);
			expect(info.deletions).toEqual([]);
			expect(info.updates[PROJECT_TABLE].map((p: string) => JSON.parse(p).syncIdHash)).toEqual(["team"]);
			expect(info.updates[TIMEBLOCK_TABLE].map((p: string) => JSON.parse(p).syncIdHash)).toEqual(["teamBlock"]);
		});

		it("only lets admins change or delete entries of other members", async () => {
			await sync(admin, {
				[PROJECT_TABLE]: [project("team", { isTeam: true })],
				[TIMEBLOCK_TABLE]: [teamTimeblock("adminBlock", "team")],
			});
			await sync(member, { [TIMEBLOCK_TABLE]: [teamTimeblock("memberBlock", "team")] });

			// The whole sync is refused (and rolled back), the client gets the entry it is not allowed to change
			const refusedUpdate = await post("/api/sync", { ...member, lastSync: 0, updates: {
				[TIMEBLOCK_TABLE]: [
					teamTimeblock("memberBlock", "team", { description: "rolled back", lastChange: 2000 }),
					teamTimeblock("adminBlock", "team", { description: "hijacked", lastChange: 2000 }),
				],
			}, deletions: [] });
			await expectRefused(refusedUpdate, TIMEBLOCK_TABLE, "adminBlock");
			const refusedProject = await post("/api/sync", { ...member, lastSync: 0, updates: {
				[PROJECT_TABLE]: [project("team", { isTeam: true, name: "hijacked", lastChange: 2000 })],
			}, deletions: [] });
			await expectRefused(refusedProject, PROJECT_TABLE, "team");
			const refusedDeletion = await post("/api/sync", { ...member, lastSync: 0, updates: {},
				deletions: [{ syncIdHash: "adminBlock", table: TIMEBLOCK_TABLE, deleteDate: 2000 }] });
			await expectRefused(refusedDeletion, TIMEBLOCK_TABLE, "adminBlock");
			expect(JSON.parse((await entry("team"))[0].payload).name).toBe("team");
			expect(await entry("adminBlock")).toHaveLength(1);
			expect(JSON.parse((await entry("adminBlock"))[0].payload).description).toBe("adminBlock");
			expect(JSON.parse((await entry("memberBlock"))[0].payload).description).toBe("memberBlock");
			
			// Clients send received entries again if their lastChange is newer than their lastSync, which is not refused
			const received = (await pull(member, TIMEBLOCK_TABLE)).find((t) => t.syncIdHash === "adminBlock")!;
			await sync(member, { [TIMEBLOCK_TABLE]: [received] });

			// Admins can change entries of others, which keep their creator
			await sync(admin, { [TIMEBLOCK_TABLE]: [teamTimeblock("memberBlock", "team", { description: "changed", lastChange: 2000 })] });
			const changed = await entry("memberBlock");
			expect(changed).toHaveLength(1);
			expect(changed[0].userId).toBe(member.userId);
			expect(JSON.parse(changed[0].payload)).toMatchObject({ description: "changed", userId: member.userId });

			const before = Date.now() - 1;
			await sync(admin, {}, [{ syncIdHash: "memberBlock", table: TIMEBLOCK_TABLE, deleteDate: 3000 }]);
			expect(await entry("memberBlock")).toEqual([]);
			const deletions = (await sync(member, {}, [], before)).deletions;
			expect(deletions.map((d: { syncIdHash: string; teamId: number }) => [d.syncIdHash, d.teamId])).toEqual([["memberBlock", teamId]]);
		});

		it("lets members with canWrite change and delete entries of others, but not manage the team", async () => {
			await sync(admin, {
				[PROJECT_TABLE]: [project("team", { isTeam: true })],
				[TIMEBLOCK_TABLE]: [teamTimeblock("adminBlock", "team"), teamTimeblock("otherBlock", "team")],
			});
			expect((await post("/api/team/setPermission", { ...admin, targetUserId: member.userId, permissions: WRITE })).success).toBe(true);
			expect((await sync(member)).permissions).toEqual(WRITE);
			
			await sync(member, { [TIMEBLOCK_TABLE]: [teamTimeblock("adminBlock", "team", { description: "changed", lastChange: 2000 })] },
				[{ syncIdHash: "otherBlock", table: TIMEBLOCK_TABLE, deleteDate: 2000 }]);
			const changed = (await entry("adminBlock"))[0];
			expect(changed.userId).toBe(admin.userId);
			expect(JSON.parse(changed.payload).description).toBe("changed");
			expect(await entry("otherBlock")).toEqual([]);
			
			// Recordings of others can only be changed by admins
			const recording = { syncIdHash: "adminRecording", lastChange: 1000, projectId: "team", isTeam: true, startTime: 0, endTime: 1000 };
			await sync(admin, { [RECORDINGS_TABLE]: [recording] });
			await expectRefused(await post("/api/sync", { ...member, lastSync: 0, updates: { [RECORDINGS_TABLE]: [{ ...recording, endTime: 5000, lastChange: 2000 }] }, deletions: [] }),
				RECORDINGS_TABLE, "adminRecording");
			await expectRefused(await post("/api/sync", { ...member, lastSync: 0, updates: {}, deletions: [{ syncIdHash: "adminRecording", table: RECORDINGS_TABLE, deleteDate: 2000 }] }),
				RECORDINGS_TABLE, "adminRecording");
			expect(JSON.parse((await entry("adminRecording"))[0].payload).endTime).toBe(1000);
			await sync(member, { [RECORDINGS_TABLE]: [{ ...recording, syncIdHash: "memberRecording" }] });
			await sync(admin, { [RECORDINGS_TABLE]: [{ ...recording, syncIdHash: "memberRecording", endTime: 5000, lastChange: 2000 }] });
			expect(JSON.parse((await entry("memberRecording"))[0].payload).endTime).toBe(5000);
			
			const { joinCode } = (await post("/api/team/request", await createMember("Carol"))).data;
			expect((await post("/api/team/search", { ...member, joinCode })).message).toBe("errorNoPermission");
			expect((await post("/api/team/setLabel", { ...member, teamLabel: "Mine" })).message).toBe("errorNoPermission");
			expect((await post("/api/team/setPermission", { ...member, targetUserId: member.userId, permissions: ADMIN })).message).toBe("errorNoPermission");
			expect((await post("/api/team/getInfo", member)).data.users[0]).not.toHaveProperty("permissions");
			
			// Demoting the last admin to write is refused as well
			expect((await post("/api/team/setPermission", { ...admin, targetUserId: admin.userId, permissions: WRITE })).message).toBe("lastAdmin");
			expect((await post("/api/team/getInfo", admin)).data.users.map((u: { permissions: unknown }) => u.permissions)).toEqual([ADMIN, WRITE]);
		});
		
		it("deletes the entries of all members together with a team project", async () => {
			await sync(member, { [PROJECT_TABLE]: [project("memberProject", { isTeam: true })] });
			await sync(admin, { [TIMEBLOCK_TABLE]: [teamTimeblock("adminBlock", "memberProject")] });

			// Members can delete their own team projects
			await sync(member, {}, [{ syncIdHash: "memberProject", table: PROJECT_TABLE, deleteDate: 2000 }]);
			expect(await entry("memberProject")).toEqual([]);
			expect(await entry("adminBlock")).toEqual([]);
		});

		it("moves existing entries into or out of the team according to isTeam", async () => {
			await sync(admin, {
				[PROJECT_TABLE]: [project("team", { isTeam: true }), project("own")],
				[TIMEBLOCK_TABLE]: [teamTimeblock("teamBlock", "team"), timeblock("ownBlock", "own")],
			});
			await sync(admin, {
				[TIMEBLOCK_TABLE]: [
					timeblock("teamBlock", "own", { isTeam: false, lastChange: 2000 }),
					teamTimeblock("ownBlock", "team", { lastChange: 2000 }),
				],
			});
			expect((await entry("teamBlock"))[0]).toMatchObject({ teamId: null, projectIdHash: "own", lastChange: 2000 });
			expect((await entry("ownBlock"))[0]).toMatchObject({ teamId, projectIdHash: "team", lastChange: 2000 });
			expect((await pull(member, TIMEBLOCK_TABLE)).map((t) => t.syncIdHash)).toEqual(["ownBlock"]);
		});
		
		it("tells other members about entries that are moved out of the team", async () => {
			await sync(admin, { [PROJECT_TABLE]: [project("team", { isTeam: true }), project("own")] });
			await sync(member, { [PROJECT_TABLE]: [project("memberOwn")], [TIMEBLOCK_TABLE]: [teamTimeblock("block", "team")] });
			const teamDeletions = async () => (await sync(admin)).deletions
				.filter((d: { syncIdHash: string }) => d.syncIdHash === "block")
				.map((d: { teamId: number | null }) => d.teamId);
			
			// Outdated changes do not move the entry
			await sync(member, { [TIMEBLOCK_TABLE]: [timeblock("block", "memberOwn", { isTeam: false, lastChange: 1000 })] });
			expect((await entry("block"))[0].teamId).toBe(teamId);
			expect(await teamDeletions()).toEqual([]);
			
			// Admins can move entries of other members out of the team (they become personal entries of their creator)
			await sync(admin, { [TIMEBLOCK_TABLE]: [timeblock("block", "own", { isTeam: false, lastChange: 2000 })] });
			expect((await entry("block"))[0]).toMatchObject({ teamId: null, userId: member.userId });
			expect(await teamDeletions()).toEqual([teamId]);
			expect((await pull(admin, TIMEBLOCK_TABLE)).map((t) => t.syncIdHash)).toEqual([]);
			
			// Moving it back removes the team deletion, even though another member moved it out
			await sync(member, { [TIMEBLOCK_TABLE]: [teamTimeblock("block", "team", { lastChange: 3000 })] });
			expect((await entry("block"))[0].teamId).toBe(teamId);
			expect(await teamDeletions()).toEqual([]);
			expect((await pull(admin, TIMEBLOCK_TABLE)).map((t) => t.syncIdHash)).toEqual(["block"]);
		});
		
		it("adds isTeam to payloads without it", async () => {
			await sync(admin, { [PROJECT_TABLE]: [project("team", { isTeam: true }), project("own")] });
			await sync(admin, { [PROJECT_TABLE]: [project("team", { lastChange: 2000 })] });
			expect(JSON.parse((await entry("team"))[0].payload).isTeam).toBe(true);
			expect(JSON.parse((await entry("own"))[0].payload).isTeam).toBe(false);
		});
		
		it("rejects team projects of users without a team", async () => {
			const loner = await createMember("Eve");
			await sync(loner, { [PROJECT_TABLE]: [project("lonely", { isTeam: true })] });
			expect(await entry("lonely")).toEqual([]);
		});

		it("keeps entries of removed members with the team without sharing them anymore", async () => {
			await sync(admin, { [PROJECT_TABLE]: [project("team", { isTeam: true })] });
			await sync(member, { [TIMEBLOCK_TABLE]: [teamTimeblock("memberBlock", "team")] });
			await post("/api/team/removeUser", { ...admin, targetUserId: member.userId });

			expect(await pull(member, PROJECT_TABLE)).toEqual([]);
			expect(await pull(member, TIMEBLOCK_TABLE)).toEqual([]);
			// Offline changes of the former member are skipped and do not create personal copies
			await sync(member, { [TIMEBLOCK_TABLE]: [teamTimeblock("memberBlock", "team", { description: "offline", lastChange: 2000 })] });
			const entries = await entry("memberBlock");
			expect(entries).toHaveLength(1);
			expect(entries[0].teamId).toBe(teamId);
			expect(JSON.parse(entries[0].payload).description).toBe("memberBlock");
			expect((await pull(admin, TIMEBLOCK_TABLE)).map((t) => t.syncIdHash)).toEqual(["memberBlock"]);
		});
	});

	describe("CalDAV", () => {
		let admin: Member;
		let member: Member;
		let teamId: number;
		
		/** CalDAV request of a new CalDAV session of [user] */
		async function calDavClient(user: Member) {
			const calDav = (await post("/api/caldavSessions/create", { ...user, description: "calendar" })).data;
			const auth = `Basic ${Buffer.from(`${user.userId}:${calDav.token}`).toString("base64")}`;
			return (method: "propfind" | "get" | "put" | "delete", path: string) => request(syncApp.app.getHttpServer())[method](`/caldav/cal/${user.userId}/${path}`)
				.set("Authorization", auth);
		}
		
		function eventIcs(uid: string, summary: string) {
			return ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Test//EN", "BEGIN:VEVENT", `UID:${uid}`, "DTSTAMP:20261109T090000Z",
				"DTSTART:20261109T090000", "DTEND:20261109T100000", `SUMMARY:${summary}`, "END:VEVENT", "END:VCALENDAR", ""].join("\r\n");
		}
		
		function todoIcs(uid: string, summary: string) {
			return ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Test//EN", "BEGIN:VTODO", `UID:${uid}`, "DTSTAMP:20261109T090000Z",
				`SUMMARY:${summary}`, "END:VTODO", "END:VCALENDAR", ""].join("\r\n");
		}
		
		beforeEach(async () => {
			admin = await createMember("Alice");
			member = await createMember("Bob");
			teamId = await createTeam(admin);
			await join(admin, member);
			await sync(admin, {
				[PROJECT_TABLE]: [project("teamProject", { isTeam: true })],
				[TIMEBLOCK_TABLE]: [teamTimeblock("adminBlock", "teamProject", { hasFloatingNotification: true })],
			});
			await sync(member, { [PROJECT_TABLE]: [project("memberProject")] });
		});
		
		it("shows team calendars and adds new events of team calendars to the team", async () => {
			const caldav = await calDavClient(member);
			const calendars = await caldav("propfind", "").set("Depth", "1").expect(207);
			expect(calendars.text).toContain("teamProject");
			expect(calendars.text).toContain("memberProject");
			const event = await caldav("get", "teamProject/adminBlock.ics").set("Accept", "text/calendar").expect(200);
			expect(event.text).toContain("SUMMARY:adminBlock");
			
			await caldav("put", "teamProject/teamEvent.ics").set("Content-Type", "text/calendar").send(eventIcs("teamEvent", "team")).expect(201);
			await caldav("put", "teamProject/teamTodo.ics").set("Content-Type", "text/calendar").send(todoIcs("teamTodo", "team")).expect(201);
			await caldav("put", "memberProject/ownEvent.ics").set("Content-Type", "text/calendar").send(eventIcs("ownEvent", "own")).expect(201);
			expect((await entry("teamEvent"))[0]).toMatchObject({ teamId, userId: member.userId });
			expect(JSON.parse((await entry("teamEvent"))[0].payload).isTeam).toBe(true);
			expect((await entry("teamTodo"))[0]).toMatchObject({ teamId, userId: member.userId });
			expect((await entry("ownEvent"))[0].teamId).toBeNull();
			expect((await pull(admin, TIMEBLOCK_TABLE)).map((t) => t.syncIdHash).sort()).toEqual(["adminBlock", "teamEvent"]);
		});
		
		it("refuses changes to events of other members unless the user is an admin", async () => {
			await sync(member, { [TIMEBLOCK_TABLE]: [teamTimeblock("memberBlock", "teamProject")] });
			const memberCalDav = await calDavClient(member);
			await memberCalDav("put", "teamProject/adminBlock.ics").set("Content-Type", "text/calendar").send(eventIcs("adminBlock", "hijacked")).expect(403);
			await memberCalDav("delete", "teamProject/adminBlock.ics").expect(403);
			expect(JSON.parse((await entry("adminBlock"))[0].payload).description).toBe("adminBlock");
			
			const adminCalDav = await calDavClient(admin);
			await adminCalDav("put", "teamProject/memberBlock.ics").set("Content-Type", "text/calendar").send(eventIcs("memberBlock", "changed")).expect(204);
			const changed = (await entry("memberBlock"))[0];
			expect(changed.userId).toBe(member.userId);
			expect(JSON.parse(changed.payload)).toMatchObject({ description: "changed", userId: member.userId, isTeam: true });
			await adminCalDav("delete", "teamProject/memberBlock.ics").expect(204);
			expect(await entry("memberBlock")).toEqual([]);
		});
		
		/** Team deletions of [syncIdHash] that [user] receives */
		async function teamDeletionsOf(user: Member, syncIdHash: string) {
			return (await sync(user)).deletions
				.filter((d: { syncIdHash: string; teamId: number | null }) => d.syncIdHash === syncIdHash && d.teamId === teamId);
		}
		
		it("tells other members about events moved into a personal calendar (put, then delete)", async () => {
			await sync(member, { [TIMEBLOCK_TABLE]: [teamTimeblock("memberBlock", "teamProject")] });
			const caldav = await calDavClient(member);
			await caldav("put", "memberProject/memberBlock.ics").set("Content-Type", "text/calendar").send(eventIcs("memberBlock", "moved")).expect(201);
			await caldav("delete", "teamProject/memberBlock.ics").expect(204);
			expect(await teamDeletionsOf(admin, "memberBlock")).toHaveLength(1);
			expect((await pull(admin, TIMEBLOCK_TABLE)).map((t) => t.syncIdHash)).toEqual(["adminBlock"]);
		});
		
		it("tells other members about events moved into a personal calendar (delete, then put)", async () => {
			await sync(member, { [TIMEBLOCK_TABLE]: [teamTimeblock("memberBlock", "teamProject")] });
			const caldav = await calDavClient(member);
			await caldav("delete", "teamProject/memberBlock.ics").expect(204);
			await caldav("put", "memberProject/memberBlock.ics").set("Content-Type", "text/calendar").send(eventIcs("memberBlock", "moved")).expect(201);
			// Re-creating the event as personal entry keeps the team deletion
			expect(await teamDeletionsOf(admin, "memberBlock")).toHaveLength(1);
			expect((await pull(admin, TIMEBLOCK_TABLE)).map((t) => t.syncIdHash)).toEqual(["adminBlock"]);
			expect((await entry("memberBlock"))[0]).toMatchObject({ teamId: null, projectIdHash: "memberProject" });
		});
		
		it("keeps the values of events of other members that CalDAV does not know", async () => {
			const adminCalDav = await calDavClient(admin);
			await adminCalDav("put", "teamProject/adminBlock.ics").set("Content-Type", "text/calendar").send(eventIcs("adminBlock", "changed")).expect(204);
			await sync(member, { [TIMEBLOCK_TABLE]: [teamTimeblock("memberBlock", "teamProject", { hasFloatingNotification: true })] });
			await adminCalDav("put", "teamProject/memberBlock.ics").set("Content-Type", "text/calendar").send(eventIcs("memberBlock", "changed")).expect(204);
			expect(JSON.parse((await entry("memberBlock"))[0].payload)).toMatchObject({ description: "changed", hasFloatingNotification: true });
		});
	});
	
	describe("payment", () => {
		let fetchMock: ReturnType<typeof vi.fn>;

		beforeEach(async () => {
			await syncApp.close();
			fetchMock = vi.fn();
			vi.stubGlobal("fetch", fetchMock);
			vi.stubEnv("IS_CLOUD", "true");
			vi.stubEnv("REVENUE_CAT_ENTITLEMENT_TEAM", TEAM_ENTITLEMENT);
			vi.stubEnv("REVENUE_CAT_ANDROID", "goog_key");
			await syncApp.init();
		});

		function respondWith(entitlements: Record<string, unknown>) {
			fetchMock.mockImplementation(async () => new Response(JSON.stringify({ subscriber: { entitlements } }), { status: 200 }));
		}

		async function expireDemo(member: Member) {
			await syncApp.db.updateTable("User").set({ paymentExpiresDate: Date.now() - DAY_MS }).where("userId", "=", member.userId).execute();
		}

		it("unlocks the sync of all members with a team subscription and locks it again when it ends", async () => {
			const admin = await createMember("Alice");
			const member = await createMember("Bob");
			const teamId = await createTeam(admin);
			await join(admin, member);
			await expireDemo(admin);
			await expireDemo(member);
			await syncApp.module.get(PaymentService).checkPayments();
			await post("/api/sync", { ...member, lastSync: 0 }, 402);

			const expiration = Date.now() + 30 * DAY_MS;
			respondWith({ [TEAM_ENTITLEMENT]: { expires_date: new Date(expiration).toISOString() } });
			const confirm = await post("/api/team/confirmPayment", { ...member, shop: "android" });
			expect(confirm.data).toEqual({ hasTeamPayment: true, paymentExpiresDate: expiration });
			const team = await syncApp.db.selectFrom("Teams").selectAll().executeTakeFirstOrThrow();
			expect(fetchMock).toHaveBeenCalledWith(
				`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(`Team-${hashSecret(`cloud-${teamId}-${team.teamToken}`)}`)}`,
				expect.anything(),
			);
			await post("/api/sync", { ...member, lastSync: 0 });
			await post("/api/sync", { ...admin, lastSync: 0 });

			// New members and new sessions get the team payment as well
			const newcomer = await createMember("Carol");
			await expireDemo(newcomer);
			await syncApp.module.get(PaymentService).checkPayments();
			await post("/api/sync", { ...newcomer, lastSync: 0 }, 402);
			await join(admin, newcomer);
			await post("/api/sync", { ...newcomer, lastSync: 0 });

			// Leaving the team locks the sync again
			await post("/api/team/leaveTeam", newcomer);
			await post("/api/sync", { ...newcomer, lastSync: 0 }, 402);

			await syncApp.db.updateTable("Teams").set({ paymentExpiresDate: Date.now() - DAY_MS }).execute();
			respondWith({});
			await syncApp.module.get(PaymentService).checkPayments();
			expect((await syncApp.db.selectFrom("Teams").select("hasTeamPayment").executeTakeFirstOrThrow()).hasTeamPayment).toBeFalsy();
			await post("/api/sync", { ...member, lastSync: 0 }, 402);
			await post("/api/sync", { ...admin, lastSync: 0 }, 402);
		});
	});
});
