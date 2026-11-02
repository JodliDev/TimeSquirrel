import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { AppModule } from "../src/app.module";
import { CalDavServer } from "../src/caldav/caldav.server";

const PROPFIND_CALENDAR = `<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:" xmlns:cs="http://calendarserver.org/ns/" xmlns:c="urn:ietf:params:xml:ns:caldav" xmlns:x="urn:unknown">
	<d:prop><d:resourcetype/><d:getetag/><cs:getctag/><d:sync-token/><c:supported-calendar-component-set/><x:unknown/></d:prop>
</d:propfind>`;

function syncCollection(syncToken: string): string {
	return `<?xml version="1.0" encoding="utf-8"?>
<sync-collection xmlns="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
	<sync-token>${syncToken}</sync-token>
	<sync-level>1</sync-level>
	<prop><getetag/><C:calendar-data/></prop>
</sync-collection>`;
}

function vcalendar(...events: string[][]): string {
	return ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Test//EN", ...events.flatMap(event => ["BEGIN:VEVENT", ...event, "END:VEVENT"]), "END:VCALENDAR", ""].join("\r\n");
}

function extractSyncToken(xml: string): string {
	return /<D:sync-token>([^<]+)<\/D:sync-token>/.exec(xml)![1];
}

describe("CalDavServer (e2e)", () => {
	let app: INestApplication<App>;

	beforeEach(async () => {
		const moduleFixture: TestingModule = await Test.createTestingModule({
			imports: [AppModule],
		}).compile();

		app = moduleFixture.createNestApplication();
		app.use(app.get(CalDavServer).middleware);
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

	it("should serve the timeblocks of a user as calendar", async () => {
		const uniqueSuffix = Date.now().toString() + Math.random().toString(36).replace(/[^a-zA-Z0-9]/g, "");
		const username = `caldavuser${uniqueSuffix}`;
		const server = app.getHttpServer();

		await request(server).post("/register").send({ username, password: "password123" }).expect(201);
		const loginRes = await request(server).post("/login").send({ username, password: "password123" }).expect(201);
		const { userId, token } = loginRes.body.data;

		const date = "2026-01-15";
		const project = { syncIdHash: `project${uniqueSuffix}`, name: "Work", color: 0, lastChange: 1000 };
		const recurring = {
			syncIdHash: `recurring${uniqueSuffix}`,
			lastChange: 1000,
			description: "Daily",
			date,
			startTime: "09:00",
			endTime: "10:00",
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
		const optionsRes = await dav("OPTIONS", "/caldav/calendars/" + userId + "/timeblocks/", auth).expect(200);
		expect(optionsRes.headers.dav).toContain("calendar-access");
		expect(optionsRes.headers.allow).toContain("PUT");
		await request(server).get("/.well-known/caldav").expect(301).expect("Location", "/caldav");

		const rootRes = await dav("PROPFIND", "/caldav/", auth, `<propfind xmlns="DAV:"><prop><current-user-principal/></prop></propfind>`)
			.set("Depth", "0")
			.expect(207);
		expect(rootRes.text).toContain(`/caldav/principals/${userId}/`);

		const principalRes = await dav("PROPFIND", `/caldav/principals/${userId}/`, auth, `<propfind xmlns="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav"><prop><C:calendar-home-set/></prop></propfind>`)
			.set("Depth", "0")
			.expect(207);
		expect(principalRes.text).toContain(`/caldav/calendars/${userId}/`);

		const calendarPath = `/caldav/calendars/${userId}/timeblocks/`;
		const calendarRes = await dav("PROPFIND", calendarPath, auth, PROPFIND_CALENDAR).set("Depth", "1").expect(207);
		expect(calendarRes.text).toMatch(/<D:resourcetype>\s*<D:collection\/>\s*<CAL:calendar\/>/);
		expect(calendarRes.text).not.toContain("VTODO");
		expect(calendarRes.text).toContain(`${calendarPath}${recurring.syncIdHash}.ics`);
		expect(calendarRes.text).toContain(`${calendarPath}${single.syncIdHash}.ics`);

		// Initial sync
		const initialSyncRes = await dav("REPORT", calendarPath, auth, syncCollection("")).expect(207);
		expect(initialSyncRes.text).toContain("DTSTART:20260115T090000\r\n");
		expect(initialSyncRes.text).toContain("COLOR:black\r\n");
		expect(initialSyncRes.text).toContain("SUMMARY:Work - Daily");
		expect(initialSyncRes.text).toContain("SUMMARY:Work - Once");
		const firstToken = extractSyncToken(initialSyncRes.text);

		// GET
		const eventPath = `${calendarPath}${recurring.syncIdHash}.ics`;
		const getRes = await dav("GET", eventPath, auth).set("Accept", "text/calendar").expect(200).expect("Content-Type", /text\/calendar/);
		expect(getRes.text).toContain("RRULE:FREQ=DAILY");
		expect(getRes.headers.etag).toBeTruthy();
		const exportRes = await dav("GET", calendarPath, auth).set("Accept", "text/calendar").expect(200);
		expect(exportRes.text).not.toContain("VTIMEZONE");
		expect(exportRes.text.match(/BEGIN:VEVENT/g)).toHaveLength(2);
		await dav("GET", `/caldav/calendars/${userId + 1}/timeblocks/${recurring.syncIdHash}.ics`, auth).expect(401);

		// Time range filter (only the recurring timeblock occurs in July)
		const queryRes = await dav("REPORT", calendarPath, auth, `<C:calendar-query xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
			<D:prop><D:getetag/></D:prop>
			<C:filter><C:comp-filter name="VCALENDAR"><C:comp-filter name="VEVENT"><C:time-range start="20260701T000000Z" end="20260801T000000Z"/></C:comp-filter></C:comp-filter></C:filter>
		</C:calendar-query>`).expect(207);
		expect(queryRes.text).toContain(recurring.syncIdHash);
		expect(queryRes.text).not.toContain(single.syncIdHash);

		// Multiget
		const multigetRes = await dav("REPORT", calendarPath, auth, `<C:calendar-multiget xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
			<D:prop><D:getetag/><C:calendar-data/></D:prop>
			<D:href>${calendarPath}${single.syncIdHash}.ics</D:href>
		</C:calendar-multiget>`).expect(207);
		expect(multigetRes.text).toContain("SUMMARY:Work - Once");
		expect(multigetRes.text).not.toContain("SUMMARY:Work - Daily");

		// Changes in the app: rename the project, delete the single timeblock, add an exception
		const override = {
			...single,
			syncIdHash: `override${uniqueSuffix}`,
			description: "Exception",
			date: "2026-07-15",
			startTime: "11:00",
			endTime: "12:00",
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

		const changesRes = await dav("REPORT", calendarPath, auth, syncCollection(firstToken)).expect(207);
		expect(changesRes.text).toContain("SUMMARY:Job - Daily");
		expect(changesRes.text).toContain("RECURRENCE-ID:20260715T090000\r\n");
		expect(changesRes.text).toMatch(new RegExp(`<D:href>${calendarPath}${single.syncIdHash}.ics</D:href>\\s*<D:status>HTTP/1.1 404 Not Found</D:status>`));
		const secondToken = extractSyncToken(changesRes.text);

		const noChangesRes = await dav("REPORT", calendarPath, auth, syncCollection(secondToken)).expect(207);
		expect(noChangesRes.text).not.toContain("<D:response>");

		// Changing the color of the project changes the color of its events
		await request(server)
			.post("/api/sync")
			.send({ userId, token, lastSync: 0, updates: { projects: [{ ...project, name: "Job", color: 0xFF0000FF, lastChange: 3000 }] } })
			.expect(201);
		const colorChangesRes = await dav("REPORT", calendarPath, auth, syncCollection(secondToken)).expect(207);
		expect(colorChangesRes.text).toContain("COLOR:blue\r\n");
		expect(colorChangesRes.text).toContain(recurring.syncIdHash);
	});

	/**
	 * Creates a user with a project and a CalDAV login. Returns helpers to use the app sync and the calendar
	 */
	async function createCalDavUser(prefix: string, getTimeblocks: (projectSyncIdHash: string) => object[] = () => []) {
		const uniqueSuffix = Date.now().toString() + Math.random().toString(36).replace(/[^a-zA-Z0-9]/g, "");
		const username = `${prefix}${uniqueSuffix}`;
		const server = app.getHttpServer();

		await request(server).post("/register").send({ username, password: "password123" }).expect(201);
		const { userId, token } = (await request(server).post("/login").send({ username, password: "password123" }).expect(201)).body.data;
		const project = { id: 1, syncIdHash: `project${uniqueSuffix}`, name: "Work", color: 0, lastChange: 1000 };
		await request(server).post("/api/sync").send({ userId, token, lastSync: 0, updates: { projects: [project], timeblocks: getTimeblocks(project.syncIdHash) } }).expect(201);
		const auth = (await request(server).post("/createCalDavLogin").send({ userId, token }).expect(201)).body.data as { userName: string; password: string };

		let lastSync = Date.now() - 1;
		const calendarPath = `/caldav/calendars/${userId}/timeblocks/`;
		return {
			uniqueSuffix,
			project,
			server,
			syncApp: async () => {
				const res = await request(server).post("/api/sync").send({ userId, token, lastSync }).expect(201);
				lastSync = Date.now() - 1;
				const data = res.body.data as { updates: Record<string, string[]>; deletions: { syncIdHash: string; tableName: string }[] };
				return {
					timeblocks: new Map(data.updates.timeblocks.map(payload => JSON.parse(payload)).map(entry => [entry.syncIdHash, entry])),
					projects: data.updates.projects.map(payload => JSON.parse(payload)),
					deletions: data.deletions.map(deletion => deletion.syncIdHash),
				};
			},
			put: (name: string, ics: string) => request(server)
				.put(`${calendarPath}${name}.ics`)
				.auth(auth.userName, auth.password)
				.set("Content-Type", "text/calendar; charset=utf-8")
				.send(ics),
			get: (name: string) => request(server).get(`${calendarPath}${name}.ics`).auth(auth.userName, auth.password),
			delete: (name: string) => request(server).delete(`${calendarPath}${name}.ics`).auth(auth.userName, auth.password),
		};
	}

	it("should store changes of calendar apps as timeblocks", async () => {
		const { uniqueSuffix, project, syncApp, put, get, delete: remove } = await createCalDavUser("caldavwriter");
		const uid = `series${uniqueSuffix}`;
		const seriesLines = [
			`UID:${uid}`,
			"DTSTAMP:20260101T000000Z",
			"DTSTART;TZID=Europe/Vienna:20260120T100000",
			"DTEND;TZID=Europe/Vienna:20260120T110000",
			"SUMMARY:Work - Meeting",
			"RRULE:FREQ=WEEKLY;COUNT=3",
		];

		// Create a recurring event
		const createRes = await put(uid, vcalendar(seriesLines)).expect(201);
		expect(createRes.headers.etag).toBeUndefined();
		let changes = await syncApp();
		expect(changes.timeblocks.get(uid)).toEqual(expect.objectContaining({
			id: 0,
			description: "Meeting",
			projectId: project.syncIdHash,
			date: "2026-01-20",
			startTime: "10:00",
			endTime: "11:00",
			recurrence: "weekly",
			endRecurrence: "2026-02-03",
			overrideFor: null,
			overrideDeletion: false,
		}));
		const getRes = await get(uid).expect(200);
		expect(getRes.text).toContain("SUMMARY:Work - Meeting");
		expect(getRes.text).toContain("RRULE:FREQ=WEEKLY;UNTIL=20260203T100000\r\n");

		// Unknown projects are created
		await put(`single${uniqueSuffix}`, vcalendar([
			`UID:single${uniqueSuffix}`,
			"DTSTART:20260121T150000Z",
			"DURATION:PT30M",
			"SUMMARY:Private - Gym",
		])).expect(201);
		changes = await syncApp();
		expect(changes.projects).toEqual([expect.objectContaining({ id: 0, name: "Private", color: 0xFFE8742B })]);
		expect(changes.timeblocks.get(`single${uniqueSuffix}`)).toEqual(expect.objectContaining({
			description: "Gym",
			projectId: changes.projects[0].syncIdHash,
			// Without a time zone in the event, its UTC wall clock times are kept
			startTime: "15:00",
			endTime: "15:30",
			recurrence: "none",
		}));

		// Exceptions: one occurrence is changed and one is excluded
		await put(uid, vcalendar(seriesLines)).set("If-Match", "\"1\"").expect(412);
		await put(uid, vcalendar(
			[...seriesLines, "EXDATE;TZID=Europe/Vienna:20260203T100000"],
			[
				`UID:${uid}`,
				"RECURRENCE-ID;TZID=Europe/Vienna:20260127T100000",
				"DTSTART;TZID=Europe/Vienna:20260127T120000",
				"DTEND;TZID=Europe/Vienna:20260127T130000",
				"SUMMARY:Work - Moved meeting",
			],
		)).set("If-Match", getRes.headers.etag).expect(204);
		changes = await syncApp();
		expect(changes.timeblocks.has(uid)).toBe(false);
		const overrides = [...changes.timeblocks.values()];
		expect(overrides).toHaveLength(2);
		expect(overrides).toEqual(expect.arrayContaining([
			expect.objectContaining({ overrideFor: uid, overrideDeletion: false, description: "Moved meeting", date: "2026-01-27", startTime: "12:00" }),
			expect.objectContaining({ overrideFor: uid, overrideDeletion: true, date: "2026-02-03", startTime: "10:00" }),
		]));
		const exceptionsRes = await get(uid).expect(200);
		expect(exceptionsRes.text).toContain("EXDATE:20260203T100000\r\n");
		expect(exceptionsRes.text).toContain("RECURRENCE-ID:20260127T100000\r\n");
		expect(exceptionsRes.text).toContain("SUMMARY:Work - Moved meeting");

		// Sending the same data again changes nothing
		await put(uid, exceptionsRes.text).expect(204);
		changes = await syncApp();
		expect(changes.timeblocks.size).toBe(0);
		expect(changes.deletions).toEqual([]);

		// Occurrences can not be moved to another day, like in the client
		const moveRes = await put(uid, vcalendar(seriesLines, [
			`UID:${uid}`,
			"RECURRENCE-ID;TZID=Europe/Vienna:20260127T100000",
			"DTSTART;TZID=Europe/Vienna:20260128T100000",
			"DTEND;TZID=Europe/Vienna:20260128T110000",
			"SUMMARY:Work - Meeting",
		])).expect(403);
		expect(moveRes.text).toContain("within their day");
		changes = await syncApp();
		expect(changes.timeblocks.size).toBe(0);
		expect(changes.deletions).toEqual([]);

		// Unsupported events
		const unsupported = async (lines: string[], message: string) => {
			const res = await put(`unsupported${uniqueSuffix}`, vcalendar([`UID:unsupported${uniqueSuffix}`, "SUMMARY:Work", ...lines])).expect(403);
			expect(res.text).toContain(message);
		};
		await unsupported(["DTSTART;VALUE=DATE:20260120", "DTEND;VALUE=DATE:20260121"], "All-day events");
		await unsupported(["DTSTART:20260120T100000Z", "DTEND:20260120T110000Z", "RRULE:FREQ=MONTHLY"], "daily and weekly");
		await unsupported(["DTSTART:20260120T100000Z", "DTEND:20260120T110000Z", "RRULE:FREQ=WEEKLY;INTERVAL=2"], "intervals");
		await unsupported(["DTSTART;TZID=Europe/Vienna:20260120T230000", "DTEND;TZID=Europe/Vienna:20260121T010000"], "same day");
		await put(`invalid${uniqueSuffix}`, "BEGIN:VCALENDAR\r\ngarbage\r\n").expect(400);

		// Deleting the series deletes its overrides
		await remove(uid).set("If-Match", "\"1\"").expect(412);
		await remove(uid).expect(204);
		await get(uid).expect(404);
		await remove(uid).expect(404);
		changes = await syncApp();
		expect(changes.deletions.sort()).toEqual([uid, ...overrides.map(entry => entry.syncIdHash)].sort());

		// Creating it again (e.g. undo) works, although devices were told about the deletion before
		await put(uid, vcalendar(seriesLines)).expect(201);
		changes = await syncApp();
		expect(changes.timeblocks.has(uid)).toBe(true);
		expect(changes.deletions).toEqual([]);
	});

	it("should only serve timeblocks as resources", async () => {
		const suffix = Date.now().toString();
		// Thursday
		const weekly = {
			id: 1,
			syncIdHash: `weekly${suffix}`,
			lastChange: 1000,
			description: "Weekly",
			date: "2026-01-15",
			startTime: "09:00",
			endTime: "10:00",
			recurrence: "weekly",
			endRecurrence: null,
			projectId: "",
			overrideFor: null as string | null,
			overrideDeletion: false,
		};
		const override = { ...weekly, syncIdHash: `override${suffix}`, recurrence: "none", date: "2026-01-22", startTime: "11:00", endTime: "12:00", overrideFor: weekly.syncIdHash };
		// Friday, which is no occurrence of the weekly timeblock
		const wrongDay = { ...override, syncIdHash: `wrongDay${suffix}`, date: "2026-01-23", startTime: "13:00", endTime: "14:00" };
		const orphan = { ...override, syncIdHash: `orphan${suffix}`, overrideFor: `missing${suffix}` };
		const { put, get } = await createCalDavUser("caldavoverrides", projectSyncIdHash => [weekly, override, wrongDay, orphan]
			.map(entry => ({ ...entry, projectId: projectSyncIdHash })));

		const weeklyRes = await get(weekly.syncIdHash).expect(200);
		expect(weeklyRes.text).toContain("RECURRENCE-ID:20260122T090000\r\n");
		expect(weeklyRes.text).not.toContain("T130000");
		for(const entry of [override, wrongDay, orphan]) {
			await get(entry.syncIdHash).expect(404);
		}
		await put(override.syncIdHash, vcalendar([`UID:${override.syncIdHash}`, "DTSTART:20260122T110000", "DTEND:20260122T120000", "SUMMARY:Work"])).expect(409);
	});

	it("should list and delete CalDAV logins", async () => {
		const uniqueSuffix = Date.now().toString() + Math.random().toString(36).replace(/[^a-zA-Z0-9]/g, "");
		const username = `caldavlogins${uniqueSuffix}`;
		const server = app.getHttpServer();

		await request(server).post("/register").send({ username, password: "password123" }).expect(201);
		const { userId, token } = (await request(server).post("/login").send({ username, password: "password123" }).expect(201)).body.data;
		const auth = (await request(server).post("/createCalDavLogin").send({ userId, token, description: "Thunderbird" }).expect(201)).body.data;
		await dav("PROPFIND", "/caldav/", auth).set("Depth", "0").expect(207);

		// Tokens are not listed, app sessions are not part of the list
		const listRes = await request(server).post("/getCalDavLogins").send({ userId, token }).expect(201);
		expect(listRes.body).toEqual({ success: true, data: [{ id: expect.any(Number), description: "Thunderbird", lastSync: null }] });
		expect((await request(server).post("/getCalDavLogins").send({ userId, token: auth.password }).expect(201)).body.success).toBe(false);

		// App sessions can not be deleted
		const [login] = listRes.body.data;
		const sessionIds = await app.get("DATABASE_CONNECTION").selectFrom("Session").select("sessionId").where("userId", "=", userId).execute();
		const appSessionId = sessionIds.map((row: { sessionId: number }) => row.sessionId).find((id: number) => id !== login.id);
		await request(server).post("/deleteCalDavLogin").send({ userId, token, id: appSessionId }).expect(201);
		expect((await request(server).post("/confirmSession").send({ userId, token }).expect(201)).body.success).toBe(true);

		await request(server).post("/deleteCalDavLogin").send({ userId, token, id: login.id }).expect(201);
		expect((await request(server).post("/getCalDavLogins").send({ userId, token }).expect(201)).body.data).toEqual([]);
		await dav("PROPFIND", "/caldav/", auth).set("Depth", "0").expect(401);
	});
});
