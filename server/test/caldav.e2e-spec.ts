import { Test, TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { AppModule } from "../src/app.module";

const PROPFIND_CALENDAR = `<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:" xmlns:cs="http://calendarserver.org/ns/" xmlns:x="urn:unknown">
	<d:prop><d:resourcetype/><d:getetag/><cs:getctag/><d:sync-token/><x:unknown/></d:prop>
</d:propfind>`;

function syncCollection(syncToken: string): string {
	return `<?xml version="1.0" encoding="utf-8"?>
<sync-collection xmlns="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
	<sync-token>${syncToken}</sync-token>
	<sync-level>1</sync-level>
	<prop><getetag/><C:calendar-data/></prop>
</sync-collection>`;
}

function extractSyncToken(xml: string): string {
	return /<D:sync-token>([^<]+)<\/D:sync-token>/.exec(xml)![1];
}

describe("CalDavController (e2e)", () => {
	let app: INestApplication<App>;

	beforeEach(async () => {
		const moduleFixture: TestingModule = await Test.createTestingModule({
			imports: [AppModule],
		}).compile();

		app = moduleFixture.createNestApplication();
		await app.init();
	});

	afterEach(async () => {
		await app.close();
	});

	function dav(method: string, path: string, auth?: { userName: string; password: string }, body?: string) {
		let req = (request(app.getHttpServer()) as any)[method.toLowerCase()](path);
		if(auth) {
			req = req.auth(auth.userName, auth.password);
		}
		if(body) {
			req = req.set("Content-Type", "application/xml; charset=utf-8").send(body);
		}
		return req as request.Test;
	}

	it("should serve the timeblocks of a user as read-only calendar", async () => {
		const uniqueSuffix = Date.now().toString() + Math.random().toString(36).replace(/[^a-zA-Z0-9]/g, "");
		const username = `caldavuser${uniqueSuffix}`;
		const server = app.getHttpServer();

		await request(server).post("/register").send({ username, password: "password123" }).expect(201);
		const loginRes = await request(server).post("/login").send({ username, password: "password123" }).expect(201);
		const { userId, token } = loginRes.body.data;

		// 2026-01-15 in Europe/Vienna
		const date = new Date("2026-01-15T00:00:00+01:00").getTime();
		const project = { syncIdHash: `project${uniqueSuffix}`, name: "Work", color: 0, lastChange: 1000 };
		const recurring = {
			syncIdHash: `recurring${uniqueSuffix}`,
			lastChange: 1000,
			description: "Daily",
			date,
			startTime: new Date("2026-01-15T09:00:00+01:00").getTime(),
			endTime: new Date("2026-01-15T10:00:00+01:00").getTime(),
			recurrence: "daily",
			endRecurrence: null,
			projectId: project.syncIdHash,
			overrideFor: null,
			overrideDeletion: false,
		};
		const single = {
			...recurring,
			syncIdHash: `single${uniqueSuffix}`,
			description: "Once",
			recurrence: "none",
		};
		await request(server)
			.post("/api/sync")
			.send({ userId, token, lastSync: 0, updates: { projects: [project], timeblocks: [recurring, single] } })
			.expect(201);

		// Timezone
		const invalidTimezoneRes = await request(server).post("/setTimezone").send({ userId, token, timezone: "Not/AZone" }).expect(201);
		expect(invalidTimezoneRes.body).toEqual({ success: false, message: "invalidTimezone" });
		const timezoneRes = await request(server).post("/setTimezone").send({ userId, token, timezone: "Europe/Vienna" }).expect(201);
		expect(timezoneRes.body.success).toBe(true);

		// CalDAV login
		const calDavLoginRes = await request(server).post("/createCalDavLogin").send({ userId, token }).expect(201);
		expect(calDavLoginRes.body.success).toBe(true);
		const auth = calDavLoginRes.body.data as { userName: string; password: string };
		expect(auth.userName).toBe(username);

		// CalDAV logins can not be used for the sync api
		const syncWithCalDavRes = await request(server).post("/api/sync").send({ userId, token: auth.password, lastSync: 0 }).expect(201);
		expect(syncWithCalDavRes.body.success).toBe(false);

		// Discovery
		await dav("PROPFIND", "/caldav/").expect(401);
		await dav("PROPFIND", "/caldav/", { userName: username, password: token }).expect(401);
		const optionsRes = await dav("OPTIONS", "/caldav/").expect(200);
		expect(optionsRes.headers.dav).toContain("calendar-access");
		await request(server).get("/.well-known/caldav").expect(301).expect("Location", "/caldav/");

		const rootRes = await dav("PROPFIND", "/caldav/", auth, `<propfind xmlns="DAV:"><prop><current-user-principal/></prop></propfind>`)
			.set("Depth", "0")
			.expect(207);
		expect(rootRes.text).toContain(`<D:current-user-principal><D:href>/caldav/${userId}/</D:href></D:current-user-principal>`);

		const principalRes = await dav("PROPFIND", `/caldav/${userId}/`, auth, `<propfind xmlns="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav"><prop><C:calendar-home-set/></prop></propfind>`)
			.set("Depth", "1")
			.expect(207);
		expect(principalRes.text).toContain(`<D:href>/caldav/${userId}/timeblocks/</D:href>`);

		const calendarRes = await dav("PROPFIND", `/caldav/${userId}/timeblocks/`, auth, PROPFIND_CALENDAR).set("Depth", "1").expect(207);
		expect(calendarRes.text).toContain("<C:calendar/>");
		expect(calendarRes.text).toContain(`/caldav/${userId}/timeblocks/${recurring.syncIdHash}.ics`);
		expect(calendarRes.text).toContain(`/caldav/${userId}/timeblocks/${single.syncIdHash}.ics`);
		expect(calendarRes.text).toContain(`<X:unknown xmlns:X="urn:unknown"/>`);
		expect(calendarRes.text).toContain("404 Not Found");

		// Initial sync
		const initialSyncRes = await dav("REPORT", `/caldav/${userId}/timeblocks/`, auth, syncCollection("")).expect(207);
		expect(initialSyncRes.text).toContain("DTSTART;TZID=Europe/Vienna:20260115T090000");
		expect(initialSyncRes.text).toContain("SUMMARY:Work - Daily");
		expect(initialSyncRes.text).toContain("SUMMARY:Work - Once");
		const firstToken = extractSyncToken(initialSyncRes.text);

		// GET
		const eventPath = `/caldav/${userId}/timeblocks/${recurring.syncIdHash}.ics`;
		const getRes = await dav("GET", eventPath, auth).expect(200).expect("Content-Type", /text\/calendar/);
		expect(getRes.text).toContain("RRULE:FREQ=DAILY");
		await dav("GET", eventPath, auth).set("If-None-Match", getRes.headers.etag).expect(304);
		await dav("PUT", eventPath, auth, "BEGIN:VCALENDAR").expect(403);
		await dav("GET", `/caldav/${userId + 1}/timeblocks/${recurring.syncIdHash}.ics`, auth).expect(404);

		// Time range filter (only the recurring timeblock occurs in July)
		const queryRes = await dav("REPORT", `/caldav/${userId}/timeblocks/`, auth, `<C:calendar-query xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
			<D:prop><D:getetag/></D:prop>
			<C:filter><C:comp-filter name="VCALENDAR"><C:comp-filter name="VEVENT"><C:time-range start="20260701T000000Z" end="20260801T000000Z"/></C:comp-filter></C:comp-filter></C:filter>
		</C:calendar-query>`).expect(207);
		expect(queryRes.text).toContain(recurring.syncIdHash);
		expect(queryRes.text).not.toContain(single.syncIdHash);

		// Changes in the app: rename the project, delete the single timeblock, add an exception
		const override = {
			...single,
			syncIdHash: `override${uniqueSuffix}`,
			description: "Exception",
			date: new Date("2026-07-15T00:00:00+02:00").getTime(),
			startTime: new Date("2026-07-15T11:00:00+02:00").getTime(),
			endTime: new Date("2026-07-15T12:00:00+02:00").getTime(),
			overrideFor: recurring.syncIdHash,
		};
		await request(server)
			.post("/api/sync")
			.send({
				userId,
				token,
				lastSync: 0,
				updates: { projects: [{ ...project, name: "Job", lastChange: 2000 }], timeblocks: [override] },
				deletions: [{ syncIdHash: single.syncIdHash, table: "timeblocks", deleteDate: 2000 }],
			})
			.expect(201);

		const changesRes = await dav("REPORT", `/caldav/${userId}/timeblocks/`, auth, syncCollection(firstToken)).expect(207);
		expect(changesRes.text).toContain("SUMMARY:Job - Daily");
		expect(changesRes.text).toContain("RECURRENCE-ID;TZID=Europe/Vienna:20260715T090000");
		expect(changesRes.text).toContain(`<D:href>/caldav/${userId}/timeblocks/${single.syncIdHash}.ics</D:href><D:status>HTTP/1.1 404 Not Found</D:status>`);
		const secondToken = extractSyncToken(changesRes.text);

		const noChangesRes = await dav("REPORT", `/caldav/${userId}/timeblocks/`, auth, syncCollection(secondToken)).expect(207);
		expect(noChangesRes.text).not.toContain("<D:response>");

		// Changing the timezone regenerates everything and invalidates old sync tokens
		await request(server).post("/setTimezone").send({ userId, token, timezone: "America/New_York" }).expect(201);
		const invalidTokenRes = await dav("REPORT", `/caldav/${userId}/timeblocks/`, auth, syncCollection(secondToken)).expect(403);
		expect(invalidTokenRes.text).toContain("valid-sync-token");
		const resyncRes = await dav("REPORT", `/caldav/${userId}/timeblocks/`, auth, syncCollection("")).expect(207);
		expect(resyncRes.text).toContain("DTSTART;TZID=America/New_York:20260115T030000");
		expect(resyncRes.text).not.toContain(single.syncIdHash);
	});
});
