import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { Kysely } from "kysely";
import { AppModule } from "../src/app.module";
import { configureApp } from "../src/configure-app";
import { KyselyDatabase } from "../src/database/definitions";
import { TimeblockPayload } from "../src/caldav/timeblock";

const CALENDAR_DATA_PROP = '<D:prop><D:getetag/><C:calendar-data/></D:prop>';
const NAMESPACES = 'xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav"';

describe("CalDAV (e2e)", () => {
	let app: INestApplication<App>;
	let db: Kysely<KyselyDatabase>;

	const suffix = Date.now().toString() + Math.random().toString(36).replace(/[^a-zA-Z0-9]/g, "");
	const ids = {
		work: `work${suffix}`,
		private: `private${suffix}`,
		recurring: `recurring${suffix}`,
		sameProjectOverride: `same${suffix}`,
		otherProjectOverride: `other${suffix}`,
		single: `single${suffix}`,
	};
	let userId: number;
	let token: string;
	let calDavToken: string;

	const recurring: TimeblockPayload = {
		syncIdHash: ids.recurring,
		lastChange: 1000,
		description: "",
		date: "2026-10-19",
		startTime: "09:00",
		endTime: "10:00",
		recurrence: "weekly",
		projectId: ids.work,
		// 2026-11-09 is replaced by an override of another project
		exceptionDates: ["2026-10-26", "2026-11-09"],
	};
	const sameProjectOverride: TimeblockPayload = {
		...recurring,
		syncIdHash: ids.sameProjectOverride,
		description: "Moved standup",
		date: "2026-11-02",
		startTime: "11:00",
		endTime: "12:00",
		recurrence: "none",
		exceptionDates: [],
		overrideFor: ids.recurring,
	};
	const otherProjectOverride: TimeblockPayload = {
		...sameProjectOverride,
		syncIdHash: ids.otherProjectOverride,
		description: "Private appointment",
		date: "2026-11-09",
		projectId: ids.private,
	};
	const single: TimeblockPayload = {
		syncIdHash: ids.single,
		lastChange: 1000,
		description: "Dentist",
		date: "2026-10-20",
		startTime: "14:00",
		endTime: "15:00",
		recurrence: "none",
		projectId: ids.private,
	};

	function calendarUrl(projectIdHash: string): string {
		return `/caldav/calendars/${userId}/${projectIdHash}/`;
	}

	function dav(method: "propfind" | "report", url: string, body: string, password = calDavToken) {
		const server = request(app.getHttpServer()) as unknown as Record<string, (url: string) => request.Test>;
		return server[method](url)
			.auth(String(userId), password)
			.set("Content-Type", "application/xml; charset=utf-8")
			.set("Depth", "1")
			.send(`<?xml version="1.0" encoding="utf-8"?>${body}`);
	}

	function calendarQuery(projectIdHash: string, filter = '<C:comp-filter name="VEVENT"/>') {
		return dav("report", calendarUrl(projectIdHash),
			`<C:calendar-query ${NAMESPACES}>${CALENDAR_DATA_PROP}<C:filter><C:comp-filter name="VCALENDAR">${filter}</C:comp-filter></C:filter></C:calendar-query>`);
	}

	function syncCollection(projectIdHash: string, syncToken: string) {
		return dav("report", calendarUrl(projectIdHash),
			`<D:sync-collection ${NAMESPACES}><D:sync-token>${syncToken}</D:sync-token><D:sync-level>1</D:sync-level>${CALENDAR_DATA_PROP}</D:sync-collection>`);
	}

	function sync(body: object) {
		return request(app.getHttpServer())
			.post("/api/sync")
			.send({ userId, token, lastSync: Date.now(), ...body })
			.expect(201);
	}

	beforeAll(async () => {
		const moduleFixture: TestingModule = await Test.createTestingModule({
			imports: [AppModule],
		}).compile();

		app = moduleFixture.createNestApplication();
		configureApp(app);
		await app.init();
		db = app.get("DATABASE_CONNECTION");

		const username = `caldav${suffix}`;
		await request(app.getHttpServer()).post("/register").send({ username, password: "password123" }).expect(201);
		const login = await request(app.getHttpServer()).post("/login").send({ username, password: "password123" }).expect(201);
		userId = login.body.data.userId;
		token = login.body.data.token;

		const calDavSession = await request(app.getHttpServer())
			.post("/api/caldavSessions/create")
			.send({ userId, token, description: "caldav" })
			.expect(201);
		expect(calDavSession.body.success).toBe(true);
		calDavToken = calDavSession.body.data.token;

		const syncRes = await sync({
			updates: {
				projects: [
					{ syncIdHash: ids.work, lastChange: 1000, name: "Work", color: 0xFF2196F3 },
					{ syncIdHash: ids.private, lastChange: 1000, name: "Private", color: 0xFF4CAF50 },
				],
				timeblocks: [recurring, sameProjectOverride, otherProjectOverride, single],
			},
		});
		expect(syncRes.body.success).toBe(true);
	});

	afterAll(async () => {
		await app.close();
	});

	it("stores the VEVENT, project and overridden timeblock of synced timeblocks", async () => {
		const row = await db
			.selectFrom("SyncEntry")
			.select(["ics", "projectIdHash", "overrideFor"])
			.where("syncIdHash", "=", ids.otherProjectOverride)
			.executeTakeFirstOrThrow();
		expect(row.projectIdHash).toBe(ids.private);
		expect(row.overrideFor).toBe(ids.recurring);
		// Only the event itself, without its recurring timeblock
		expect(row.ics).toContain(`UID:${ids.otherProjectOverride}`);
		expect(row.ics).not.toContain("RECURRENCE-ID");
	});

	it("only accepts CalDAV sessions", async () => {
		await dav("propfind", `/caldav/calendars/${userId}/`, `<D:propfind ${NAMESPACES}><D:prop><D:displayname/></D:prop></D:propfind>`, token)
			.expect(401);
		await dav("propfind", `/caldav/calendars/${userId}/`, `<D:propfind ${NAMESPACES}><D:prop><D:displayname/></D:prop></D:propfind>`, "wrong")
			.expect(401);

		const syncRes = await request(app.getHttpServer())
			.post("/api/sync")
			.send({ userId, token: calDavToken, lastSync: 0 })
			.expect(201);
		expect(syncRes.body.success).toBe(false);
	});

	it("manages CalDAV sessions", async () => {
		const server = app.getHttpServer();
		await request(server).post("/api/caldavSessions/create").send({ userId, token: calDavToken }).expect(201)
			.expect(res => expect(res.body.success).toBe(false));

		const created = await request(server).post("/api/caldavSessions/create").send({ userId, token, description: "phone" }).expect(201);
		const { sessionId, token: phoneToken } = created.body.data;
		await dav("propfind", `/caldav/calendars/${userId}/`, `<D:propfind ${NAMESPACES}><D:prop><D:displayname/></D:prop></D:propfind>`, phoneToken)
			.expect(207);

		const list = await request(server).post("/api/caldavSessions/list").send({ userId, token }).expect(201);
		expect(list.body.data.map((s: { description: string }) => s.description)).toEqual(["caldav", "phone"]);
		expect(list.body.data[1]).toMatchObject({ sessionId, token: phoneToken });

		// Only CalDAV sessions can be deleted
		const otherSession = await db.selectFrom("Session").select("sessionId").where("token", "=", token).executeTakeFirstOrThrow();
		await request(server).post("/api/caldavSessions/delete").send({ userId, token, sessionId: otherSession.sessionId }).expect(201);
		await request(server).post("/api/caldavSessions/delete").send({ userId, token, sessionId }).expect(201);
		await dav("propfind", `/caldav/calendars/${userId}/`, `<D:propfind ${NAMESPACES}><D:prop><D:displayname/></D:prop></D:propfind>`, phoneToken)
			.expect(401);
		const listAfter = await request(server).post("/api/caldavSessions/list").send({ userId, token }).expect(201);
		expect(listAfter.body.data.map((s: { description: string }) => s.description)).toEqual(["caldav"]);
	});

	it("lists every project as read-only calendar", async () => {
		const res = await dav("propfind", `/caldav/calendars/${userId}/`,
			`<D:propfind ${NAMESPACES}><D:prop><D:displayname/><D:resourcetype/></D:prop></D:propfind>`)
			.expect(207);
		expect(res.text).toContain(calendarUrl(ids.work));
		expect(res.text).toContain(calendarUrl(ids.private));
		expect(res.text).toContain("Work");
		expect(res.text).toContain("Private");

		await request(app.getHttpServer())
			.put(`${calendarUrl(ids.work)}new.ics`)
			.auth(String(userId), calDavToken)
			.set("Content-Type", "text/calendar")
			.send("BEGIN:VCALENDAR\r\nEND:VCALENDAR\r\n")
			.expect(res => expect(res.status).toBeGreaterThanOrEqual(400));
	});

	it("combines recurring timeblocks with their overrides of the same project", async () => {
		const res = await calendarQuery(ids.work).expect(207);
		expect(res.text).toContain(`${calendarUrl(ids.work)}${ids.recurring}.ics`);
		// The override of the same project is part of the resource of the recurring timeblock
		expect(res.text).not.toContain(`${ids.sameProjectOverride}.ics`);
		expect(res.text).toContain("RRULE:FREQ=WEEKLY");
		expect(res.text).toContain("EXDATE:20261026T090000");
		expect(res.text).toContain("EXDATE:20261109T090000");
		expect(res.text).toContain("RECURRENCE-ID:20261102T090000");
		expect(res.text).toContain("SUMMARY:Work");
		expect(res.text).toContain("SUMMARY:Moved standup");
		expect(res.text).not.toContain("Private appointment");
	});

	it("lists overrides of another project in the calendar of their project", async () => {
		const res = await calendarQuery(ids.private).expect(207);
		expect(res.text).toContain(`${calendarUrl(ids.private)}${ids.otherProjectOverride}.ics`);
		expect(res.text).toContain(`${calendarUrl(ids.private)}${ids.single}.ics`);
		expect(res.text).toContain("SUMMARY:Private appointment");
		expect(res.text).not.toContain("RECURRENCE-ID");
	});

	it("filters by time range", async () => {
		const res = await calendarQuery(ids.private,
			'<C:comp-filter name="VEVENT"><C:time-range start="20261020T000000Z" end="20261021T000000Z"/></C:comp-filter>')
			.expect(207);
		expect(res.text).toContain(`${ids.single}.ics`);
		expect(res.text).not.toContain(`${ids.otherProjectOverride}.ics`);
	});

	it("returns single resources", async () => {
		const res = await request(app.getHttpServer())
			.get(`${calendarUrl(ids.work)}${ids.recurring}.ics`)
			.auth(String(userId), calDavToken)
			.set("Accept", "text/calendar")
			.expect(200);
		expect(res.text).toContain("BEGIN:VCALENDAR");
		expect(res.text).toContain(`UID:${ids.recurring}`);
		expect(res.text).toContain("RECURRENCE-ID:20261102T090000");

		await request(app.getHttpServer())
			.get(`${calendarUrl(ids.work)}${ids.sameProjectOverride}.ics`)
			.auth(String(userId), calDavToken)
			.set("Accept", "text/calendar")
			.expect(404);
	});

	it("reports changes and deletions since a sync token", async () => {
		const initial = await syncCollection(ids.work, "").expect(207);
		const syncToken = /<D:sync-token>([^<]+)<\/D:sync-token>/.exec(initial.text)?.[1];
		expect(syncToken).toBeDefined();
		expect(initial.text).toContain(`${ids.recurring}.ics`);

		const privateInitial = await syncCollection(ids.private, "").expect(207);
		const privateSyncToken = /<D:sync-token>([^<]+)<\/D:sync-token>/.exec(privateInitial.text)?.[1];

		// Nothing changed yet
		const unchanged = await syncCollection(ids.work, syncToken!).expect(207);
		expect(unchanged.text).not.toContain(".ics");

		await sync({
			deletions: [{ syncIdHash: ids.sameProjectOverride, table: "timeblocks", deleteDate: 2000 }],
			updates: { timeblocks: [{ ...single, description: "Dentist (moved)", lastChange: 2000 }] },
		});

		const workChanges = await syncCollection(ids.work, syncToken!).expect(207);
		// The resource of the recurring timeblock changed, as its override was deleted
		expect(workChanges.text).toContain(`${ids.recurring}.ics`);
		expect(workChanges.text).not.toContain("RECURRENCE-ID");
		expect(workChanges.text).toMatch(new RegExp(`${ids.sameProjectOverride}\\.ics</D:href>\\s*<D:status>HTTP/1.1 404`));
		// Changed timeblocks of other calendars are reported as removed (they might have been moved from this calendar)
		expect(workChanges.text).toMatch(new RegExp(`${ids.single}\\.ics</D:href>\\s*<D:status>HTTP/1.1 404`));
		expect(workChanges.text).not.toContain("Dentist");

		const privateChanges = await syncCollection(ids.private, privateSyncToken!).expect(207);
		expect(privateChanges.text).toContain("SUMMARY:Dentist (moved)");
		// Deletions of other calendars are not reported
		expect(privateChanges.text).not.toContain(`${ids.sameProjectOverride}.ics`);
	});

	it("reports timeblocks that moved to another project as deleted", async () => {
		const initial = await syncCollection(ids.private, "").expect(207);
		const syncToken = /<D:sync-token>([^<]+)<\/D:sync-token>/.exec(initial.text)?.[1];

		await sync({ updates: { timeblocks: [{ ...single, projectId: ids.work, lastChange: 3000 }] } });

		const privateChanges = await syncCollection(ids.private, syncToken!).expect(207);
		expect(privateChanges.text).toMatch(new RegExp(`${ids.single}\\.ics</D:href>\\s*<D:status>HTTP/1.1 404`));
		const workChanges = await syncCollection(ids.work, syncToken!).expect(207);
		expect(workChanges.text).toContain(`${calendarUrl(ids.work)}${ids.single}.ics`);
		expect(workChanges.text).toContain("SUMMARY:Dentist");
	});

	it("rejects unknown and outdated sync tokens", async () => {
		for(const syncToken of ["something", "urn:timesquirrel:sync:1000"]) {
			const res = await syncCollection(ids.work, syncToken).expect(403);
			expect(res.text).toContain("valid-sync-token");
		}
	});
});
