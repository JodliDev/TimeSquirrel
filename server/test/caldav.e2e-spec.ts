import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { TestingModule } from "@nestjs/testing";
import { INestApplication } from "@nestjs/common";
import request from "supertest";
import { App } from "supertest/types";
import { Kysely } from "kysely";
import { createTestingModule, startApp } from "./test-module";
import { KyselyDatabase } from "../src/database/definitions";
import { PROJECT_TABLE, TASK_TABLE, TIMEBLOCK_TABLE } from "../src/services/sync.service";

const SYNC_COLLECTION = (syncToken: string) => `<?xml version="1.0" encoding="utf-8"?>
<D:sync-collection xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
	<D:sync-token>${syncToken}</D:sync-token>
	<D:sync-level>1</D:sync-level>
	<D:prop><D:getetag/><C:calendar-data/></D:prop>
</D:sync-collection>`;

const PROPFIND_CALENDARS = `<?xml version="1.0" encoding="utf-8"?>
<D:propfind xmlns:D="DAV:" xmlns:CS="http://calendarserver.org/ns/" xmlns:I="http://apple.com/ns/ical/">
	<D:prop><D:displayname/><D:sync-token/><CS:getctag/><I:calendar-color/></D:prop>
</D:propfind>`;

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

function extractSyncToken(body: string): string {
	return body.match(/<D:sync-token>([^<]+)<\/D:sync-token>/)![1];
}

describe("CalDav (e2e)", () => {
	let app: INestApplication<App>;
	let db: Kysely<KyselyDatabase>;
	let userId: number;
	let appToken: string;
	let auth: string;
	let suffix: string;

	async function sync(updates: Record<string, unknown[]>, deletions: unknown[] = []) {
		const res = await request(app.getHttpServer())
			.post("/api/sync")
			.send({ userId, token: appToken, updates, deletions })
			.expect(201);
		expect(res.body.success).toBe(true);
	}

	/** Returns the updates and deletions the server sends to a client with [cursor] */
	async function pull(cursor: number = 0) {
		const res = await request(app.getHttpServer())
			.post("/api/sync")
			.send({ userId, token: appToken, cursor, updates: {}, deletions: [] })
			.expect(201);
		const timeblocks = (res.body.data.updates[TIMEBLOCK_TABLE] as string[]).map(payload => JSON.parse(payload));
		const projects = (res.body.data.updates[PROJECT_TABLE] as string[]).map(payload => JSON.parse(payload));
		const tasks = (res.body.data.updates[TASK_TABLE] as string[]).map(payload => JSON.parse(payload));
		return { projects, timeblocks, tasks, deletions: res.body.data.deletions as { syncIdHash: string; tableName: string }[] };
	}

	function putEvent(path: string, ...lines: string[]) {
		const ics = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Test//EN", ...lines, "END:VCALENDAR", ""].join("\r\n");
		return request(app.getHttpServer()).put(`/caldav/cal/${userId}/${path}`)
			.set("Authorization", auth)
			.set("Content-Type", "text/calendar; charset=utf-8")
			.send(ics);
	}

	function caldav(method: "propfind" | "proppatch" | "mkcalendar" | "report" | "get" | "put" | "delete", path: string) {
		return request(app.getHttpServer())[method](`/caldav/cal/${userId}/${path}`)
			.set("Authorization", auth)
			.set("Content-Type", "application/xml; charset=utf-8");
	}

	beforeEach(async () => {
		const moduleFixture: TestingModule = await createTestingModule().compile();

		app = moduleFixture.createNestApplication();
		await startApp(app);
		db = moduleFixture.get("DATABASE_CONNECTION");

		suffix = Date.now().toString() + Math.random().toString(36).replace(/[^a-zA-Z0-9]/g, "");
		const login = await request(app.getHttpServer()).post("/api/user/createUser").send({description: "test"}).expect(201);
		userId = login.body.data.userId;
		appToken = login.body.data.token;

		const calDavToken = `caldav${suffix}`;
		await db.insertInto("Session").values({
			userId,
			token: calDavToken,
			expires: Date.now() + 1000 * 60 * 60,
			description: "caldav",
			isCalDav: true,
		}).execute();
		auth = `Basic ${Buffer.from(`${userId}:${calDavToken}`).toString("base64")}`;
	});

	afterEach(async () => {
		await app.close();
		await db.destroy();
	});

	it("only accepts CalDav sessions", async () => {
		await request(app.getHttpServer()).propfind(`/caldav/cal/${userId}/`).expect(401);

		const appAuth = `Basic ${Buffer.from(`${userId}:${appToken}`).toString("base64")}`;
		await request(app.getHttpServer()).propfind(`/caldav/cal/${userId}/`).set("Authorization", appAuth).expect(401);

		const wrongUser = `Basic ${Buffer.from(`${userId + 1}:caldav${suffix}`).toString("base64")}`;
		await request(app.getHttpServer()).propfind(`/caldav/cal/${userId}/`).set("Authorization", wrongUser).expect(401);
	});

	it("lists projects as calendars and serves timeblocks as events", async () => {
		const project1 = `p1${suffix}`;
		const project2 = `p2${suffix}`;
		const main = `main${suffix}`;
		await sync({
			[PROJECT_TABLE]: [
				{ syncIdHash: project1, lastChange: 1000, name: "Project 1", color: 0xFF336699 },
				{ syncIdHash: project2, lastChange: 1000, name: "Project 2", color: 0xFFFF0000 },
			],
			[TIMEBLOCK_TABLE]: [
				// Overrides are sent before their main entry on purpose
				timeblock(`same${suffix}`, project1, { overrideFor: main, date: "2026-11-16", startTime: "13:00", endTime: "14:00" }),
				timeblock(`other${suffix}`, project2, { overrideFor: main, date: "2026-11-23" }),
				timeblock(main, project1, { recurrence: "WEEKLY", exceptionDates: ["2026-11-23"] }),
			],
		});

		const calendars = await caldav("propfind", "").set("Depth", "1").send(PROPFIND_CALENDARS).expect(207);
		expect(calendars.text).toContain("Project 1");
		expect(calendars.text).toContain("#336699");
		expect(calendars.text).toContain("Project 2");

		const report1 = await caldav("report", `${project1}/`).send(SYNC_COLLECTION("")).expect(207);
		expect(report1.text).toContain(`${main}.ics`);
		// The override of the same project is part of the main event
		expect(report1.text).not.toContain(`same${suffix}.ics`);
		expect(report1.text).toContain("RECURRENCE-ID:20261116T090000");
		expect(report1.text).toContain("EXDATE:20261123T090000");

		const report2 = await caldav("report", `${project2}/`).send(SYNC_COLLECTION("")).expect(207);
		expect(report2.text).toContain(`other${suffix}.ics`);
		expect(report2.text).not.toContain(`${main}.ics`);

		const event = await caldav("get", `${project1}/${main}.ics`).set("Accept", "text/calendar").expect(200);
		expect(event.text).toContain("RRULE:FREQ=WEEKLY");
		expect(event.text).toContain("DTSTART:20261116T130000");
	});

	it("reports changed and deleted events since the sync token", async () => {
		const project = `p${suffix}`;
		const main = `main${suffix}`;
		const override = `override${suffix}`;
		const single = `single${suffix}`;
		await sync({
			[PROJECT_TABLE]: [{ syncIdHash: project, lastChange: 1000, name: "Project", color: 0 }],
			[TIMEBLOCK_TABLE]: [
				timeblock(main, project, { recurrence: "DAILY" }),
				timeblock(override, project, { overrideFor: main, date: "2026-11-10", startTime: "15:00", endTime: "16:00" }),
				timeblock(single, project),
			],
		});

		const initial = await caldav("report", `${project}/`).send(SYNC_COLLECTION("")).expect(207);
		const syncToken = extractSyncToken(initial.text);
		expect(initial.text).toContain(`${single}.ics`);
		expect(initial.text).toContain("DTSTART:20261110T150000");

		const unchanged = await caldav("report", `${project}/`).send(SYNC_COLLECTION(syncToken)).expect(207);
		expect(unchanged.text).not.toContain(".ics");

		// Deleting the override changes the main event, deleting the single timeblock removes its event
		await sync({}, [
			{ syncIdHash: override, table: TIMEBLOCK_TABLE, deleteDate: 2000 },
			{ syncIdHash: single, table: TIMEBLOCK_TABLE, deleteDate: 2000 },
		]);

		const changed = await caldav("report", `${project}/`).send(SYNC_COLLECTION(syncToken)).expect(207);
		expect(changed.text).toContain(`${main}.ics`);
		expect(changed.text).not.toContain("RECURRENCE-ID");
		expect(changed.text).toMatch(new RegExp(`${single}\\.ics</D:href>\\s*<D:status>HTTP/1.1 404`));
	});

	it("creates, moves and deletes events", async () => {
		const project1 = `p1${suffix}`;
		const project2 = `p2${suffix}`;
		const eventId = `created${suffix}`;
		await sync({
			[PROJECT_TABLE]: [
				{ syncIdHash: project1, lastChange: 1000, name: "Project 1", color: 0 },
				{ syncIdHash: project2, lastChange: 1000, name: "Project 2", color: 0 },
			],
		});
		const event = ["BEGIN:VEVENT", `UID:${eventId}`, "DTSTAMP:20261101T000000Z", "DTSTART:20261109T090000", "DTEND:20261109T103000", "SUMMARY:Created", "END:VEVENT"];

		const created = await putEvent(`${project1}/${eventId}.ics`, ...event).expect(201);
		// The stored event differs from the sent one, so the client has to fetch it again
		expect(created.headers.etag).toBeUndefined();

		const afterCreate = await pull();
		expect(afterCreate[TIMEBLOCK_TABLE]).toEqual([expect.objectContaining({
			syncIdHash: eventId, projectId: project1, description: "Created", date: "2026-11-09", startTime: "09:00", endTime: "10:30", recurrence: "none",
		})]);
		const fetched = await caldav("get", `${project1}/${eventId}.ics`).set("Accept", "text/calendar").expect(200);
		expect(fetched.text).toContain("SUMMARY:Created");

		// Moving: the event is created in the new calendar and deleted in the old one
		await putEvent(`${project2}/${eventId}.ics`, ...event).expect(201);
		await caldav("delete", `${project1}/${eventId}.ics`).expect(204);
		const afterMove = await pull();
		expect(afterMove[TIMEBLOCK_TABLE]).toEqual([]);
		expect(afterMove.deletions).toEqual([expect.objectContaining({ syncIdHash: eventId })]);

		await caldav("delete", `${project2}/${eventId}.ics`).expect(204);
		const afterDelete = await pull();
		expect(afterDelete[TIMEBLOCK_TABLE]).toEqual([]);
		expect(afterDelete.deletions).toEqual([expect.objectContaining({ syncIdHash: eventId, tableName: TIMEBLOCK_TABLE })]);

		// Creating an event with the id of a deleted timeblock removes the deletion
		await putEvent(`${project1}/${eventId}.ics`, ...event).expect(201);
		expect((await pull()).deletions).toEqual([]);
	});

	it("writes changed occurrences of recurring events as overrides", async () => {
		const project = `p${suffix}`;
		const main = `main${suffix}`;
		await sync({
			[PROJECT_TABLE]: [{ syncIdHash: project, lastChange: 1000, name: "Project", color: 0 }],
			[TIMEBLOCK_TABLE]: [timeblock(main, project, { recurrence: "DAILY" })],
		});
		const master = ["BEGIN:VEVENT", `UID:${main}`, "DTSTAMP:20261101T000000Z", "DTSTART:20261109T090000", "DTEND:20261109T100000", "RRULE:FREQ=DAILY;UNTIL=20261120T235959", "EXDATE:20261111T090000", "SUMMARY:Daily", "END:VEVENT"];
		const changed = ["BEGIN:VEVENT", `UID:${main}`, "DTSTAMP:20261101T000000Z", "RECURRENCE-ID:20261110T090000", "DTSTART:20261110T130000", "DTEND:20261110T140000", "SUMMARY:Changed", "END:VEVENT"];

		await putEvent(`${project}/${main}.ics`, ...master, ...changed).expect(204);
		const afterUpdate = await pull();
		expect(afterUpdate[TIMEBLOCK_TABLE]).toHaveLength(2);
		expect(afterUpdate[TIMEBLOCK_TABLE]).toContainEqual(expect.objectContaining({
			syncIdHash: main, description: "Daily", endRecurrence: "2026-11-20", exceptionDates: ["2026-11-11"],
		}));
		expect(afterUpdate[TIMEBLOCK_TABLE]).toContainEqual(expect.objectContaining({
			overrideFor: main, projectId: project, date: "2026-11-10", startTime: "13:00", description: "Changed",
		}));
		const override = afterUpdate[TIMEBLOCK_TABLE].find(entry => entry.overrideFor === main);

		const fetched = await caldav("get", `${project}/${main}.ics`).set("Accept", "text/calendar").expect(200);
		expect(fetched.text).toContain("RECURRENCE-ID:20261110T090000");

		// Writing the same occurrence again keeps the override
		await putEvent(`${project}/${main}.ics`, ...master, ...changed).expect(204);
		expect((await pull())[TIMEBLOCK_TABLE]).toContainEqual(expect.objectContaining({ syncIdHash: override.syncIdHash, description: "Changed" }));

		// Removing the occurrence from the event deletes the override
		await putEvent(`${project}/${main}.ics`, ...master).expect(204);
		const afterRemove = await pull();
		expect(afterRemove[TIMEBLOCK_TABLE]).toEqual([expect.objectContaining({ syncIdHash: main })]);
		expect(afterRemove.deletions).toEqual([expect.objectContaining({ syncIdHash: override.syncIdHash })]);
	});

	it("serves tasks as todos and creates, changes and deletes them", async () => {
		const project = `p${suffix}`;
		const synced = `synced${suffix}`;
		const created = `created${suffix}`;
		await sync({
			[PROJECT_TABLE]: [{ syncIdHash: project, lastChange: 1000, name: "Project", color: 0 }],
			[TIMEBLOCK_TABLE]: [timeblock(`block${suffix}`, project)],
			[TASK_TABLE]: [{ syncIdHash: synced, lastChange: 1000, title: "Synced", description: "Details", isDone: true, completeDate: Date.UTC(2026, 10, 3, 14, 30), priority: 1, sortOrder: 815000000, dueDate: "2026-12-10", reminderDate: Date.UTC(2026, 11, 9, 8, 30), tags: ["Work", "Home"], projectId: project }],
		});

		const initial = await caldav("report", `${project}/`).send(SYNC_COLLECTION("")).expect(207);
		const syncToken = extractSyncToken(initial.text);
		expect(initial.text).toContain(`${synced}.ics`);
		expect(initial.text).toContain(`block${suffix}.ics`);
		expect(initial.text).toContain("BEGIN:VTODO");
		expect(initial.text).toContain("STATUS:COMPLETED");
		expect(initial.text).toContain("CATEGORIES:Work,Home");
		expect(initial.text).toContain("PRIORITY:1");
		expect(initial.text).toContain("DUE;VALUE=DATE:20261210");
		expect(initial.text).toContain("TRIGGER;VALUE=DATE-TIME:20261209T083000Z");
		expect(initial.text).toContain("X-APPLE-SORT-ORDER:815000000");
		expect(initial.text).toContain("COMPLETED:20261103T143000Z");

		const todosOnly = await caldav("report", `${project}/`).send(`<?xml version="1.0" encoding="utf-8"?>
<C:calendar-query xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
	<D:prop><D:getetag/></D:prop>
	<C:filter><C:comp-filter name="VCALENDAR"><C:comp-filter name="VTODO"/></C:comp-filter></C:filter>
</C:calendar-query>`).expect(207);
		expect(todosOnly.text).toContain(`${synced}.ics`);
		expect(todosOnly.text).not.toContain(`block${suffix}.ics`);

		const todo = (...lines: string[]) => ["BEGIN:VTODO", `UID:${created}`, "DTSTAMP:20261101T000000Z", ...lines, "END:VTODO"];
		await putEvent(`${project}/${created}.ics`, ...todo("SUMMARY:Created", "DUE:20261120T120000Z", "CATEGORIES:Errand", "PRIORITY:9", "X-APPLE-SORT-ORDER:12",
			"BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:Created", "TRIGGER;VALUE=DATE-TIME:20261119T090000Z", "END:VALARM")).expect(201);
		expect((await pull())[TASK_TABLE]).toEqual(expect.arrayContaining([expect.objectContaining({
			syncIdHash: created, projectId: project, title: "Created", description: "", isDone: false, priority: 9, sortOrder: 12, dueDate: "2026-11-20", reminderDate: Date.UTC(2026, 10, 19, 9), tags: ["Errand"],
		})]));

		await putEvent(`${project}/${created}.ics`, ...todo("SUMMARY:Done", "STATUS:COMPLETED", "COMPLETED:20261105T080000Z")).expect(204);
		// The sort order is kept, since the ics has none
		expect((await pull())[TASK_TABLE]).toEqual(expect.arrayContaining([expect.objectContaining({
			syncIdHash: created, title: "Done", isDone: true, completeDate: Date.UTC(2026, 10, 5, 8), sortOrder: 12,
		})]));
		const fetched = await caldav("get", `${project}/${created}.ics`).set("Accept", "text/calendar").expect(200);
		expect(fetched.text).toContain("SUMMARY:Done");

		// Ids of other objects cannot be reused for a different component type
		await putEvent(`${project}/block${suffix}.ics`, "BEGIN:VTODO", `UID:block${suffix}`, "SUMMARY:Conflict", "END:VTODO").expect(409);
		await putEvent(`${project}/${created}.ics`, ...todo("SUMMARY:Daily", "RRULE:FREQ=DAILY")).expect(403);

		await caldav("delete", `${project}/${created}.ics`).expect(204);
		const afterDelete = await pull();
		expect(afterDelete[TASK_TABLE]).toEqual([expect.objectContaining({ syncIdHash: synced })]);
		expect(afterDelete.deletions).toEqual([expect.objectContaining({ syncIdHash: created, tableName: TASK_TABLE })]);

		const changed = await caldav("report", `${project}/`).send(SYNC_COLLECTION(syncToken)).expect(207);
		expect(changed.text).toMatch(new RegExp(`${created}\\.ics</D:href>\\s*<D:status>HTTP/1.1 404`));
		expect(changed.text).not.toContain(`${synced}.ics`);
	});

	it("rejects unsupported events and unknown calendars", async () => {
		const project = `p${suffix}`;
		await sync({ [PROJECT_TABLE]: [{ syncIdHash: project, lastChange: 1000, name: "Project", color: 0 }] });
		const event = (...lines: string[]) => ["BEGIN:VEVENT", "UID:event", "DTSTAMP:20261101T000000Z", "DTSTART:20261109T090000", "DTEND:20261109T100000", ...lines, "END:VEVENT"];

		await putEvent(`${project}/yearly.ics`, ...event("RRULE:FREQ=YEARLY")).expect(403);
		await putEvent(`unknown${suffix}/event.ics`, ...event()).expect(404);
		expect((await pull())[TIMEBLOCK_TABLE]).toEqual([]);
	});

	it("creates, changes and deletes calendars", async () => {
		const calendarId = `cal${suffix}`;
		await caldav("mkcalendar", `${calendarId}/`).send(`<?xml version="1.0" encoding="utf-8"?>
<C:mkcalendar xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav" xmlns:I="http://apple.com/ns/ical/">
	<D:set><D:prop><D:displayname>Created</D:displayname><I:calendar-color>#336699FF</I:calendar-color></D:prop></D:set>
</C:mkcalendar>`).expect(201);
		expect((await pull())[PROJECT_TABLE]).toEqual([expect.objectContaining({ syncIdHash: calendarId, name: "Created", color: 0xFF336699 })]);
		await caldav("mkcalendar", `${calendarId}/`).expect(405);

		await caldav("proppatch", `${calendarId}/`).send(`<?xml version="1.0" encoding="utf-8"?>
<D:propertyupdate xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav" xmlns:I="http://apple.com/ns/ical/">
	<D:set><D:prop><D:displayname>Changed</D:displayname><C:calendar-description>Ignored</C:calendar-description></D:prop></D:set>
</D:propertyupdate>`).expect(207);
		expect((await pull())[PROJECT_TABLE]).toEqual([expect.objectContaining({ syncIdHash: calendarId, name: "Changed", color: 0xFF336699 })]);
		const calendars = await caldav("propfind", "").set("Depth", "1").send(PROPFIND_CALENDARS).expect(207);
		expect(calendars.text).toContain("Changed");

		const eventId = `event${suffix}`;
		await putEvent(`${calendarId}/${eventId}.ics`, "BEGIN:VEVENT", `UID:${eventId}`, "DTSTAMP:20261101T000000Z", "DTSTART:20261109T090000", "DTEND:20261109T100000", "END:VEVENT").expect(201);
		await sync({ [TASK_TABLE]: [{ syncIdHash: `task${suffix}`, lastChange: 1000, title: "Task", projectId: calendarId }] });

		await caldav("delete", `${calendarId}/`).expect(204);
		const afterDelete = await pull();
		expect(afterDelete[PROJECT_TABLE]).toEqual([]);
		expect(afterDelete[TIMEBLOCK_TABLE]).toEqual([]);
		expect(afterDelete[TASK_TABLE]).toEqual([]);
		// Children are deleted by the client via cascade, so only the project needs a deletion
		expect(afterDelete.deletions).toEqual([expect.objectContaining({ syncIdHash: calendarId, tableName: PROJECT_TABLE })]);
		await caldav("propfind", `${calendarId}/`).expect(404);
	});
});
