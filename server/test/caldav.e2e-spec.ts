import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { Test, TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { AppModule } from "../src/app.module";
import { CalDavServer } from "../src/caldav/caldav.server";
import { CalDavService, TOMBSTONE_RETENTION } from "../src/caldav/caldav.service";

const PROPFIND_CALENDAR = `<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:" xmlns:cs="http://calendarserver.org/ns/" xmlns:c="urn:ietf:params:xml:ns:caldav" xmlns:x="urn:unknown">
	<d:prop><d:resourcetype/><d:getetag/><cs:getctag/><d:sync-token/><c:supported-calendar-component-set/><x:unknown/></d:prop>
</d:propfind>`;

const PROPFIND_HOME = `<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:" xmlns:a="http://apple.com/ns/ical/">
	<d:prop><d:resourcetype/><d:displayname/><a:calendar-color/></d:prop>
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

let fixtureCount = 0;

/**
 * Returns a timeblock payload (Thursday 2026-01-15, 09:00 - 10:00, no recurrence) with a unique syncIdHash that starts with [name]
 */
function timeblock(name: string, extra: Record<string, unknown> = {}) {
	return {
		id: 1,
		syncIdHash: `${name}${Date.now()}${fixtureCount++}`,
		lastChange: 1000,
		description: "",
		date: "2026-01-15",
		startTime: "09:00",
		endTime: "10:00",
		recurrence: "none",
		endRecurrence: null as string | null,
		projectId: "",
		overrideFor: null as string | null,
		overrideDeletion: false,
		...extra,
	};
}

/**
 * Returns a weekly timeblock (on Thursdays, starting 2026-01-15) and an override that moves its second occurrence to 11:00
 */
function weeklyWithOverride(projectId: string, overrideProjectId = projectId) {
	const weekly = timeblock("weekly", { description: "Weekly", recurrence: "weekly", projectId });
	const override = timeblock("override", {
		description: "Elsewhere",
		date: "2026-01-22",
		startTime: "11:00",
		endTime: "12:00",
		projectId: overrideProjectId,
		overrideFor: weekly.syncIdHash,
	});
	return { weekly, override };
}

/**
 * Waits until the clock moved on, so changes get a newer syncDate than the ones before
 */
function nextMillisecond(): Promise<void> {
	return new Promise(resolve => setTimeout(resolve, 2));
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

	/**
	 * Creates a user with the projects "Work" and "Private", the timeblocks returned by [options.timeblocks] and a CalDAV login.
	 * Returns the timeblocks and helpers to use the app sync and the calendars
	 */
	async function createCalDavUser<T extends object = never>(prefix: string, options: {
		timeblocks?: (projects: { work: string; privateProject: string }) => T[];
		loginDescription?: string;
	} = {}) {
		const uniqueSuffix = Date.now().toString() + Math.random().toString(36).replace(/[^a-zA-Z0-9]/g, "");
		const username = `${prefix}${uniqueSuffix}`;
		const server = app.getHttpServer();

		await request(server).post("/register").send({ username, password: "password123" }).expect(201);
		const { userId, token } = (await request(server).post("/login").send({ username, password: "password123" }).expect(201)).body.data;
		const project = { id: 1, syncIdHash: `work${uniqueSuffix}`, name: "Work", color: 0, lastChange: 1000 };
		const privateProject = { id: 2, syncIdHash: `private${uniqueSuffix}`, name: "Private", color: 0xFF0000FF, lastChange: 1000 };
		const timeblocks = options.timeblocks?.({ work: project.syncIdHash, privateProject: privateProject.syncIdHash }) ?? [];
		await request(server)
			.post("/api/sync")
			.send({ userId, token, lastSync: 0, updates: { projects: [project, privateProject], timeblocks } })
			.expect(201);
		const loginRes = await request(server).post("/createCalDavLogin").send({ userId, token, description: options.loginDescription }).expect(201);
		const login = loginRes.body.data as { userName: number; password: string };
		const auth = { userName: String(login.userName), password: login.password };

		let lastSync = Date.now() - 1;
		const homePath = `/caldav/calendars/${userId}/`;
		const calendarPath = (calendarId = project.syncIdHash) => `${homePath}${calendarId}/`;
		const withAuth = (req: request.Test) => req.auth(auth.userName, auth.password);
		return {
			timeblocks,
			uniqueSuffix,
			userId,
			token,
			auth,
			project,
			privateProject,
			server,
			homePath,
			calendarPath,
			syncApp: async () => {
				const res = await request(server).post("/api/sync").send({ userId, token, lastSync }).expect(201);
				lastSync = Date.now() - 1;
				const data = res.body.data as { updates: Record<string, string[]>; deletions: { syncIdHash: string; tableName: string }[] };
				return {
					timeblocks: new Map((data.updates.timeblocks ?? []).map(payload => JSON.parse(payload)).map(entry => [entry.syncIdHash, entry])),
					projects: (data.updates.projects ?? []).map(payload => JSON.parse(payload)),
					deletions: data.deletions.map(deletion => deletion.syncIdHash),
				};
			},
			syncUpdates: (updates: object, deletions: object[] = []) => request(server)
				.post("/api/sync")
				.send({ userId, token, lastSync: 0, updates, deletions })
				.expect(201),
			put: (name: string, ics: string, calendarId?: string) => withAuth(request(server).put(`${calendarPath(calendarId)}${name}.ics`))
				.set("Content-Type", "text/calendar; charset=utf-8")
				.send(ics),
			get: (name: string, calendarId?: string) => withAuth(request(server).get(`${calendarPath(calendarId)}${name}.ics`)),
			delete: (name: string, calendarId?: string) => withAuth(request(server).delete(`${calendarPath(calendarId)}${name}.ics`)),
			sync: (syncToken: string, calendarId?: string) => dav("REPORT", calendarPath(calendarId), auth, syncCollection(syncToken)).expect(207),
		};
	}

	it("should serve the timeblocks of every project as calendar", async () => {
		const user = await createCalDavUser("caldavuser", {
			timeblocks: ({ work, privateProject }) => [
				timeblock("recurring", { description: "Daily", recurrence: "daily", projectId: work }),
				timeblock("single", { description: "Once", projectId: work }),
				timeblock("privateBlock", { projectId: privateProject }),
			],
		});
		const [recurring, single, privateBlock] = user.timeblocks;
		const { userId, token, auth, project, privateProject, server, homePath, calendarPath, syncUpdates, sync } = user;

		// CalDAV logins can not be used for the sync api
		const syncWithCalDavRes = await request(server).post("/api/sync").send({ userId, token: auth.password, lastSync: 0 }).expect(201);
		expect(syncWithCalDavRes.body.success).toBe(false);

		// Discovery
		await dav("PROPFIND", "/caldav/").expect(401);
		await dav("PROPFIND", "/caldav/", { userName: String(userId), password: token }).expect(401);
		const optionsRes = await dav("OPTIONS", calendarPath(), auth).expect(200);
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
		expect(principalRes.text).toContain(homePath);
		const principalNameRes = await dav("PROPFIND", `/caldav/principals/${userId}/`, auth, `<propfind xmlns="DAV:"><prop><displayname/></prop></propfind>`)
			.set("Depth", "0")
			.expect(207);
		expect(principalNameRes.text).toContain(`<D:displayname>${userId}</D:displayname>`);

		// One calendar per project
		const propfindHome = () => dav("PROPFIND", homePath, auth, PROPFIND_HOME).set("Depth", "1").expect(207);
		const homeRes = await propfindHome();
		expect(homeRes.text).toContain(calendarPath(project.syncIdHash));
		expect(homeRes.text).toContain(calendarPath(privateProject.syncIdHash));
		expect(homeRes.text).toContain("<D:displayname>Work</D:displayname>");
		expect(homeRes.text).toContain("<D:displayname>Private</D:displayname>");
		expect(homeRes.text).toMatch(/calendar-color[^>]*>#000000</);
		expect(homeRes.text).toMatch(/calendar-color[^>]*>#0000FF</);

		const workPath = calendarPath(project.syncIdHash);
		const privatePath = calendarPath(privateProject.syncIdHash);
		const calendarRes = await dav("PROPFIND", workPath, auth, PROPFIND_CALENDAR).set("Depth", "1").expect(207);
		expect(calendarRes.text).toMatch(/<D:resourcetype>\s*<D:collection\/>\s*<CAL:calendar\/>/);
		expect(calendarRes.text).not.toContain("VTODO");
		expect(calendarRes.text).toContain(`${workPath}${recurring.syncIdHash}.ics`);
		expect(calendarRes.text).toContain(`${workPath}${single.syncIdHash}.ics`);
		expect(calendarRes.text).not.toContain(String(privateBlock.syncIdHash));
		await dav("PROPFIND", calendarPath("missing"), auth, PROPFIND_CALENDAR).set("Depth", "1").expect(404);

		// Initial sync
		const initialSyncRes = await sync("");
		expect(initialSyncRes.text).toContain("DTSTART:20260115T090000\r\n");
		expect(initialSyncRes.text).toContain("SUMMARY:Daily\r\n");
		expect(initialSyncRes.text).toContain("SUMMARY:Once\r\n");
		expect(initialSyncRes.text).not.toMatch(/COLOR:|CATEGORIES:/);
		const firstToken = extractSyncToken(initialSyncRes.text);
		const privateSyncRes = await sync("", privateProject.syncIdHash);
		// Without a description, the project name is the summary
		expect(privateSyncRes.text).toContain("SUMMARY:Private\r\n");
		expect(privateSyncRes.text).not.toContain(String(recurring.syncIdHash));
		const firstPrivateToken = extractSyncToken(privateSyncRes.text);

		// GET
		const eventPath = `${workPath}${recurring.syncIdHash}.ics`;
		const getRes = await dav("GET", eventPath, auth).set("Accept", "text/calendar").expect(200).expect("Content-Type", /text\/calendar/);
		expect(getRes.text).toContain("RRULE:FREQ=DAILY");
		expect(getRes.headers.etag).toBeTruthy();
		const exportRes = await dav("GET", workPath, auth).set("Accept", "text/calendar").expect(200);
		expect(exportRes.text).not.toContain("VTIMEZONE");
		expect(exportRes.text.match(/BEGIN:VEVENT/g)).toHaveLength(2);
		await dav("GET", `${privatePath}${recurring.syncIdHash}.ics`, auth).expect(404);
		await dav("GET", `/caldav/calendars/${userId + 1}/${project.syncIdHash}/${recurring.syncIdHash}.ics`, auth).expect(401);

		// Time range filter (only the recurring timeblock occurs in July)
		const queryRes = await dav("REPORT", workPath, auth, `<C:calendar-query xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
			<D:prop><D:getetag/></D:prop>
			<C:filter><C:comp-filter name="VCALENDAR"><C:comp-filter name="VEVENT"><C:time-range start="20260701T000000Z" end="20260801T000000Z"/></C:comp-filter></C:comp-filter></C:filter>
		</C:calendar-query>`).expect(207);
		expect(queryRes.text).toContain(String(recurring.syncIdHash));
		expect(queryRes.text).not.toContain(String(single.syncIdHash));

		// Multiget
		const multigetRes = await dav("REPORT", workPath, auth, `<C:calendar-multiget xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
			<D:prop><D:getetag/><C:calendar-data/></D:prop>
			<D:href>${workPath}${single.syncIdHash}.ics</D:href>
		</C:calendar-multiget>`).expect(207);
		expect(multigetRes.text).toContain("SUMMARY:Once");
		expect(multigetRes.text).not.toContain("SUMMARY:Daily");

		// Changes in the app: rename the project, delete the single timeblock, add exceptions in both projects
		const sameProjectOverride = {
			...single,
			syncIdHash: `sameProject${user.uniqueSuffix}`,
			description: "Exception",
			date: "2026-07-16",
			startTime: "11:00",
			endTime: "12:00",
			overrideFor: recurring.syncIdHash,
		};
		const otherProjectOverride = { ...sameProjectOverride, syncIdHash: `otherProject${user.uniqueSuffix}`, description: "Elsewhere", date: "2026-07-15", projectId: privateProject.syncIdHash };
		await syncUpdates(
			{ projects: [{ ...project, name: "Job", lastChange: 2000 }], timeblocks: [sameProjectOverride, otherProjectOverride] },
			[{ syncIdHash: single.syncIdHash, table: "timeblocks", deleteDate: 2000 }],
		);

		const changesRes = await sync(firstToken);
		expect(changesRes.text).toContain("SUMMARY:Daily");
		expect(changesRes.text).toContain("RECURRENCE-ID:20260716T090000\r\n");
		// The exception of the other project is in its own calendar
		expect(changesRes.text).toContain("EXDATE:20260715T090000\r\n");
		expect(changesRes.text).not.toContain(otherProjectOverride.syncIdHash);
		expect(changesRes.text).toMatch(new RegExp(`<D:href>${workPath}${single.syncIdHash}.ics</D:href>\\s*<D:status>HTTP/1.1 404 Not Found</D:status>`));
		const secondToken = extractSyncToken(changesRes.text);
		const privateChangesRes = await sync(firstPrivateToken, privateProject.syncIdHash);
		expect(privateChangesRes.text).toContain(`${privatePath}${otherProjectOverride.syncIdHash}.ics`);
		expect(privateChangesRes.text).toContain("SUMMARY:Elsewhere\r\n");
		expect(privateChangesRes.text).toContain("DTSTART:20260715T110000\r\n");
		expect(privateChangesRes.text).not.toContain("RECURRENCE-ID");
		const secondPrivateToken = extractSyncToken(privateChangesRes.text);

		const noChangesRes = await sync(secondToken);
		expect(noChangesRes.text).not.toContain("<D:response>");

		// Changes of the project change its calendar
		await syncUpdates({ projects: [{ ...project, name: "Job", color: 0xFF00FF00, lastChange: 3000 }] });
		const changedHomeRes = await propfindHome();
		expect(changedHomeRes.text).toContain("<D:displayname>Job</D:displayname>");
		expect(changedHomeRes.text).toMatch(/calendar-color[^>]*>#00FF00</);

		// Moving the exception into the project of its timeblock moves it into its calendar
		await syncUpdates({ timeblocks: [{ ...otherProjectOverride, projectId: project.syncIdHash, lastChange: 4000 }] });
		const movedRes = await sync(secondPrivateToken, privateProject.syncIdHash);
		expect(movedRes.text).toMatch(new RegExp(`<D:href>${privatePath}${otherProjectOverride.syncIdHash}.ics</D:href>\\s*<D:status>HTTP/1.1 404 Not Found</D:status>`));
		const movedWorkRes = await sync(secondToken);
		expect(movedWorkRes.text).toContain("RECURRENCE-ID:20260715T090000\r\n");
		expect(movedWorkRes.text).not.toContain("EXDATE");

		// Deleting a project in the app removes its calendar
		await syncUpdates({}, [{ syncIdHash: privateProject.syncIdHash, table: "projects", deleteDate: 5000 }]);
		const deletedHomeRes = await propfindHome();
		expect(deletedHomeRes.text).not.toContain(privatePath);
		await dav("GET", `${privatePath}${privateBlock.syncIdHash}.ics`, auth).expect(404);

		// Tombstones are only kept for a fixed time
		const db = app.get("DATABASE_CONNECTION");
		const getTombstone = () => db.selectFrom("CalDavTombstone").select("calDavTombstoneId")
			.where("userId", "=", userId).where("resourceId", "=", single.syncIdHash).executeTakeFirst();
		expect(await getTombstone()).toBeDefined();
		await db.updateTable("CalDavTombstone").set({ syncDate: Date.now() - TOMBSTONE_RETENTION - 1000 })
			.where("userId", "=", userId).where("resourceId", "=", single.syncIdHash).execute();
		// Regenerating events prunes old tombstones
		await syncUpdates({ timeblocks: [{ ...recurring, description: "Daily!", lastChange: 6000 }] });
		expect((await sync(secondToken)).text).toContain("SUMMARY:Daily!");
		expect(await getTombstone()).toBeUndefined();
	});

	it("should keep resources, sync tokens and tombstones up to date", async () => {
		const user = await createCalDavUser("caldavregenerate", {
			timeblocks: ({ work }) => [...Object.values(weeklyWithOverride(work)), timeblock("plain", { projectId: work })],
		});
		const { timeblocks: [weekly, override, plain], userId, project, privateProject, get, sync, syncUpdates } = user;
		const etag = async (name: string) => (await get(name).expect(200)).headers.etag;
		const deleted = (name: string) => new RegExp(`${name}.ics</D:href>\\s*<D:status>HTTP/1.1 404 Not Found</D:status>`);

		// Renaming a project only changes the events without description
		const weeklyEtag = await etag(weekly.syncIdHash);
		const plainEtag = await etag(plain.syncIdHash);
		const firstToken = extractSyncToken((await sync("")).text);
		await nextMillisecond();
		await syncUpdates({ projects: [{ ...project, name: "Job", lastChange: 2000 }] });
		expect(await etag(weekly.syncIdHash)).toBe(weeklyEtag);
		expect(await etag(plain.syncIdHash)).not.toBe(plainEtag);
		const renamedRes = await sync(firstToken);
		expect(renamedRes.text).toContain("SUMMARY:Job\r\n");
		expect(renamedRes.text).not.toContain(weekly.syncIdHash);

		// Deleting an exception changes the resource of its timeblock, although the VEVENT of the timeblock stays the same
		const secondToken = extractSyncToken(renamedRes.text);
		await nextMillisecond();
		await syncUpdates({}, [{ syncIdHash: override.syncIdHash, table: "timeblocks", deleteDate: 3000 }]);
		expect(await etag(weekly.syncIdHash)).not.toBe(weeklyEtag);
		const exceptionDeletedRes = await sync(secondToken);
		expect(exceptionDeletedRes.text).toContain(`${weekly.syncIdHash}.ics`);
		expect(exceptionDeletedRes.text).not.toContain("RECURRENCE-ID");
		expect(exceptionDeletedRes.text).not.toContain("404 Not Found");

		// Moving a timeblock into another project leaves a tombstone in its old calendar
		const workToken = extractSyncToken(exceptionDeletedRes.text);
		const privateToken = extractSyncToken((await sync("", privateProject.syncIdHash)).text);
		await nextMillisecond();
		await syncUpdates({ timeblocks: [{ ...plain, projectId: privateProject.syncIdHash, lastChange: 4000 }] });
		await get(plain.syncIdHash).expect(404);
		expect((await sync(workToken)).text).toMatch(deleted(plain.syncIdHash));
		expect((await sync(privateToken, privateProject.syncIdHash)).text).toContain("SUMMARY:Private\r\n");

		// Moving it back removes the tombstone and leaves one in the other calendar
		await nextMillisecond();
		await syncUpdates({ timeblocks: [{ ...plain, lastChange: 5000 }] });
		const movedBackRes = await sync(workToken);
		expect(movedBackRes.text).toContain(`${plain.syncIdHash}.ics`);
		expect(movedBackRes.text).not.toContain("404 Not Found");
		expect((await sync(privateToken, privateProject.syncIdHash)).text).toMatch(deleted(plain.syncIdHash));

		// Events that were never generated (e.g. after a database migration) are generated on startup
		const db = app.get("DATABASE_CONNECTION");
		await db.updateTable("SyncEntry")
			.set({ ics: null, calDavResourceId: null, calDavSyncDate: null, rangeStart: null, rangeEnd: null })
			.where("userId", "=", userId)
			.execute();
		await get(weekly.syncIdHash).expect(404);
		await app.get(CalDavService).onModuleInit();
		expect((await get(weekly.syncIdHash).expect(200)).text).toContain("SUMMARY:Weekly\r\n");
		expect((await get(plain.syncIdHash).expect(200)).text).toContain("SUMMARY:Job\r\n");
	});

	it("should store changes of calendar apps as timeblocks", async () => {
		const { uniqueSuffix, project, privateProject, syncApp, put, get, delete: remove } = await createCalDavUser("caldavwriter");
		const uid = `series${uniqueSuffix}`;
		const seriesLines = [
			`UID:${uid}`,
			"DTSTAMP:20260101T000000Z",
			"DTSTART;TZID=Europe/Vienna:20260120T100000",
			"DTEND;TZID=Europe/Vienna:20260120T110000",
			"SUMMARY:Meeting",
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
		expect(getRes.text).toContain("SUMMARY:Meeting");
		expect(getRes.text).toContain("RRULE:FREQ=WEEKLY;UNTIL=20260203T100000\r\n");

		// The calendar is the project. A summary that is the project name is no description
		await put(`single${uniqueSuffix}`, vcalendar([
			`UID:single${uniqueSuffix}`,
			"DTSTART:20260121T150000Z",
			"DURATION:PT30M",
			"SUMMARY:Private",
		]), privateProject.syncIdHash).expect(201);
		changes = await syncApp();
		expect(changes.projects).toEqual([]);
		expect(changes.timeblocks.get(`single${uniqueSuffix}`)).toEqual(expect.objectContaining({
			description: "",
			projectId: privateProject.syncIdHash,
			// Without a time zone in the event, its UTC wall clock times are kept
			startTime: "15:00",
			endTime: "15:30",
			recurrence: "none",
		}));
		await put(`unknown${uniqueSuffix}`, vcalendar([`UID:unknown${uniqueSuffix}`, "DTSTART:20260121T150000Z", "SUMMARY:Lost"]), "missing").expect(404);

		// Exceptions: one occurrence is changed and one is excluded
		await put(uid, vcalendar(seriesLines)).set("If-Match", "\"1\"").expect(412);
		await put(uid, vcalendar(
			[...seriesLines, "EXDATE;TZID=Europe/Vienna:20260203T100000"],
			[
				`UID:${uid}`,
				"RECURRENCE-ID;TZID=Europe/Vienna:20260127T100000",
				"DTSTART;TZID=Europe/Vienna:20260127T120000",
				"DTEND;TZID=Europe/Vienna:20260127T130000",
				"SUMMARY:Moved meeting",
			],
		)).set("If-Match", getRes.headers.etag).expect(204);
		changes = await syncApp();
		expect(changes.timeblocks.has(uid)).toBe(false);
		const overrides = [...changes.timeblocks.values()];
		expect(overrides).toHaveLength(2);
		expect(overrides).toEqual(expect.arrayContaining([
			expect.objectContaining({ overrideFor: uid, overrideDeletion: false, description: "Moved meeting", date: "2026-01-27", startTime: "12:00", projectId: project.syncIdHash }),
			expect.objectContaining({ overrideFor: uid, overrideDeletion: true, date: "2026-02-03", startTime: "10:00" }),
		]));
		const exceptionsRes = await get(uid).expect(200);
		expect(exceptionsRes.text).toContain("EXDATE:20260203T100000\r\n");
		expect(exceptionsRes.text).toContain("RECURRENCE-ID:20260127T100000\r\n");
		expect(exceptionsRes.text).toContain("SUMMARY:Moved meeting");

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
			"SUMMARY:Meeting",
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

		// Writing a resource into another calendar moves it (with its exceptions) into that project
		await put(uid, exceptionsRes.text, privateProject.syncIdHash).expect(201);
		changes = await syncApp();
		expect(changes.timeblocks.get(uid)).toEqual(expect.objectContaining({ projectId: privateProject.syncIdHash }));
		expect([...changes.timeblocks.values()].filter(entry => entry.overrideFor === uid && !entry.overrideDeletion))
			.toEqual([expect.objectContaining({ projectId: privateProject.syncIdHash, description: "Moved meeting" })]);
		await get(uid).expect(404);
		await get(uid, privateProject.syncIdHash).expect(200);

		// Deleting the series deletes its overrides
		await remove(uid).expect(404);
		await remove(uid, privateProject.syncIdHash).set("If-Match", "\"1\"").expect(412);
		await remove(uid, privateProject.syncIdHash).expect(204);
		await get(uid, privateProject.syncIdHash).expect(404);
		await remove(uid, privateProject.syncIdHash).expect(404);
		changes = await syncApp();
		expect(changes.deletions.sort()).toEqual([uid, ...overrides.map(entry => entry.syncIdHash)].sort());

		// Creating it again (e.g. undo) works, although devices were told about the deletion before
		await put(uid, vcalendar(seriesLines)).expect(201);
		changes = await syncApp();
		expect(changes.timeblocks.has(uid)).toBe(true);
		expect(changes.deletions).toEqual([]);
	});

	it("should only serve timeblocks as resources", async () => {
		const { timeblocks: [weekly, override, wrongDay, orphan], put, get } = await createCalDavUser("caldavoverrides", {
			timeblocks: ({ work }) => {
				const { weekly, override } = weeklyWithOverride(work);
				return [
					weekly,
					override,
					// Friday, which is no occurrence of the weekly timeblock
					{ ...override, syncIdHash: `wrongDay${override.syncIdHash}`, date: "2026-01-23", startTime: "13:00", endTime: "14:00" },
					{ ...override, syncIdHash: `orphan${override.syncIdHash}`, overrideFor: "missing" },
				];
			},
		});

		const weeklyRes = await get(weekly.syncIdHash).expect(200);
		expect(weeklyRes.text).toContain("RECURRENCE-ID:20260122T090000\r\n");
		expect(weeklyRes.text).not.toContain("T130000");
		for(const entry of [override, wrongDay, orphan]) {
			await get(entry.syncIdHash).expect(404);
		}
		await put(override.syncIdHash, vcalendar([`UID:${override.syncIdHash}`, "DTSTART:20260122T110000", "DTEND:20260122T120000", "SUMMARY:Work"])).expect(409);
	});

	it("should store changes of occurrences in another calendar than their timeblock", async () => {
		const { timeblocks: [weekly, override], privateProject, put, get, delete: remove, syncApp } = await createCalDavUser("caldavoccurrence", {
			timeblocks: ({ work, privateProject }) => Object.values(weeklyWithOverride(work, privateProject)),
		});
		const occurrence = (lines: string[]) => vcalendar([`UID:${override.syncIdHash}`, ...lines]);

		// Sending the timeblock back unchanged keeps the occurrence in the other calendar
		const weeklyRes = await get(weekly.syncIdHash).expect(200);
		expect(weeklyRes.text).toContain("EXDATE:20260122T090000\r\n");
		await put(weekly.syncIdHash, weeklyRes.text).expect(204);
		let changes = await syncApp();
		expect(changes.timeblocks.size).toBe(0);
		expect(changes.deletions).toEqual([]);

		// Changing the occurrence
		const occurrenceRes = await get(override.syncIdHash, privateProject.syncIdHash).expect(200);
		expect(occurrenceRes.text).toContain("SUMMARY:Elsewhere\r\n");
		await put(override.syncIdHash, occurrence(["DTSTART:20260122T130000", "DTEND:20260122T140000", "SUMMARY:Later"]), privateProject.syncIdHash).expect(204);
		changes = await syncApp();
		expect(changes.timeblocks.get(override.syncIdHash)).toEqual(expect.objectContaining({
			overrideFor: weekly.syncIdHash,
			overrideDeletion: false,
			projectId: privateProject.syncIdHash,
			description: "Later",
			date: "2026-01-22",
			startTime: "13:00",
			endTime: "14:00",
		}));
		const movedRes = await put(override.syncIdHash, occurrence(["DTSTART:20260123T130000", "DTEND:20260123T140000", "SUMMARY:Later"]), privateProject.syncIdHash).expect(403);
		expect(movedRes.text).toContain("within their day");
		await put(override.syncIdHash, occurrence(["DTSTART:20260122T130000", "DTEND:20260122T140000", "RRULE:FREQ=DAILY"]), privateProject.syncIdHash).expect(403);

		// Deleting the occurrence deletes it from the timeblock
		await remove(override.syncIdHash, privateProject.syncIdHash).expect(204);
		changes = await syncApp();
		expect(changes.deletions).toEqual([]);
		expect(changes.timeblocks.get(override.syncIdHash)).toEqual(expect.objectContaining({
			overrideFor: weekly.syncIdHash,
			overrideDeletion: true,
			date: "2026-01-22",
			startTime: "09:00",
		}));
		await get(override.syncIdHash, privateProject.syncIdHash).expect(404);
		expect((await get(weekly.syncIdHash).expect(200)).text).toContain("EXDATE:20260122T090000\r\n");
	});

	it("should create and delete projects as calendars", async () => {
		const { uniqueSuffix, auth, homePath, calendarPath, put, get, syncApp } = await createCalDavUser("caldavcalendars");
		const calendarId = `new${uniqueSuffix}`;
		const mkcalendar = () => dav("MKCALENDAR", calendarPath(calendarId), auth, `<?xml version="1.0" encoding="utf-8"?>
<C:mkcalendar xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav" xmlns:A="http://apple.com/ns/ical/">
	<D:set><D:prop><D:displayname>Hobby</D:displayname><A:calendar-color>#FF0000FF</A:calendar-color></D:prop></D:set>
</C:mkcalendar>`);

		await mkcalendar().expect(201);
		let changes = await syncApp();
		expect(changes.projects).toEqual([expect.objectContaining({ id: 0, syncIdHash: calendarId, name: "Hobby", color: 0xFFFF0000 })]);
		await mkcalendar().expect(405);
		const homeRes = await dav("PROPFIND", homePath, auth, PROPFIND_HOME).set("Depth", "1").expect(207);
		expect(homeRes.text).toContain(calendarPath(calendarId));
		expect(homeRes.text).toContain("<D:displayname>Hobby</D:displayname>");

		// Renaming and recoloring a calendar changes its project
		const proppatch = (props: string) => dav("PROPPATCH", calendarPath(calendarId), auth, `<?xml version="1.0" encoding="utf-8"?>
<D:propertyupdate xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav" xmlns:A="http://apple.com/ns/ical/">
	<D:set><D:prop>${props}</D:prop></D:set>
</D:propertyupdate>`).expect(207);
		const proppatchRes = await proppatch("<D:displayname>Sports</D:displayname><A:calendar-color>#00FF00</A:calendar-color><A:calendar-order>3</A:calendar-order>");
		expect(proppatchRes.text).not.toMatch(/HTTP\/1.1 (4|5)\d\d/);
		expect(proppatchRes.text).toContain("Sports");
		changes = await syncApp();
		expect(changes.projects).toEqual([expect.objectContaining({ syncIdHash: calendarId, name: "Sports", color: 0xFF00FF00 })]);
		expect(changes.projects[0].lastChange).toBeGreaterThan(0);
		expect(changes.deletions).toEqual([]);
		const renamedHomeRes = await dav("PROPFIND", homePath, auth, PROPFIND_HOME).set("Depth", "1").expect(207);
		expect(renamedHomeRes.text).toContain("<D:displayname>Sports</D:displayname>");
		expect(renamedHomeRes.text).toMatch(/calendar-color[^>]*>#00FF00</);

		// Empty names and invalid colors are ignored, unchanged values are not synced again
		await proppatch("<D:displayname> </D:displayname><A:calendar-color>green</A:calendar-color>");
		await proppatch("<D:displayname>Sports</D:displayname>");
		changes = await syncApp();
		expect(changes.projects).toEqual([]);
		// Replacing the whole calendar is not supported
		await dav("PUT", calendarPath(calendarId), auth).set("Content-Type", "text/calendar").send(vcalendar()).expect(403);

		// Deleting a calendar deletes its project and timeblocks
		await put(`event${uniqueSuffix}`, vcalendar([`UID:event${uniqueSuffix}`, "DTSTART:20260121T150000", "DTEND:20260121T160000", "SUMMARY:Climbing"]), calendarId).expect(201);
		changes = await syncApp();
		expect(changes.timeblocks.get(`event${uniqueSuffix}`)).toEqual(expect.objectContaining({ projectId: calendarId }));
		await dav("DELETE", calendarPath(calendarId), auth).expect(204);
		changes = await syncApp();
		expect(changes.deletions.sort()).toEqual([calendarId, `event${uniqueSuffix}`].sort());
		await get(`event${uniqueSuffix}`, calendarId).expect(404);
		await dav("DELETE", calendarPath(calendarId), auth).expect(404);
		const deletedHomeRes = await dav("PROPFIND", homePath, auth, PROPFIND_HOME).set("Depth", "1").expect(207);
		expect(deletedHomeRes.text).not.toContain(calendarPath(calendarId));

		// It can be created again
		await mkcalendar().expect(201);
		changes = await syncApp();
		expect(changes.projects).toEqual([expect.objectContaining({ syncIdHash: calendarId })]);
		expect(changes.deletions).toEqual([]);
	});

	it("should list and delete CalDAV logins", async () => {
		const { userId, token, auth, server } = await createCalDavUser("caldavlogins", { loginDescription: "Thunderbird" });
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
