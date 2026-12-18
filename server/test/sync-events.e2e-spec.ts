import { afterEach, beforeEach, describe, expect, it } from "vitest";
import http from "node:http";
import { AddressInfo } from "node:net";
import { createSyncApp } from "./sync-app";
import { PROJECT_TABLE } from "../src/services/sync.service";
import { SyncEvent, SyncNotifier } from "../src/services/sync-notifier.service";

interface Member {
	userId: number;
	token: string;
}

/** An open event stream of /api/sync/events */
interface EventStream {
	statusCode: number;
	/** The `sync` events that were received so far */
	events: SyncEvent[];
	/** Resolves once the server closed the stream */
	closed: Promise<void>;
	/** Resolves with the next `sync` event, or rejects after [timeoutMs] */
	next(timeoutMs?: number): Promise<SyncEvent>;
	close(): void;
}

function project(syncIdHash: string, values: Record<string, unknown> = {}) {
	return { syncIdHash, lastChange: 1000, name: syncIdHash, color: 0, ...values };
}

describe("Sync events (e2e)", () => {
	const syncApp = createSyncApp();
	const post = (path: string, body: object, expectedStatus?: number) => syncApp.post(path, body, expectedStatus);
	const streams: EventStream[] = [];

	beforeEach(async () => {
		await syncApp.init();
		// The tests do not need to wait for the window of a real server
		syncApp.module.get(SyncNotifier).coalesceMs = 10;
	});

	afterEach(async () => {
		for(const stream of streams.splice(0)) {
			stream.close();
		}
		await syncApp.close();
	});

	function openStream(member: Member): Promise<EventStream> {
		const { port } = (syncApp.app.getHttpServer() as unknown as http.Server).address() as AddressInfo;
		const body = JSON.stringify(member);
		return new Promise((resolve, reject) => {
			const req = http.request({
				host: "127.0.0.1",
				port,
				path: "/api/sync/events",
				method: "POST",
				headers: { "Content-Type": "application/json", "Content-Length": Buffer.byteLength(body) },
			}, (res) => {
				const events: SyncEvent[] = [];
				const waiting: ((event: SyncEvent) => void)[] = [];
				let buffer = "";
				let resolveClosed: () => void;
				const closed = new Promise<void>((resolve) => resolveClosed = resolve);
				res.setEncoding("utf8");
				res.on("data", (chunk: string) => {
					buffer += chunk;
					let end: number;
					while((end = buffer.indexOf("\n\n")) !== -1) {
						const block = buffer.slice(0, end);
						buffer = buffer.slice(end + 2);
						const lines = block.split("\n");
						if(!lines.includes("event: sync")) {
							continue;
						}
						const data = lines.find((line) => line.startsWith("data: "))!.slice("data: ".length);
						const event = JSON.parse(data) as SyncEvent;
						events.push(event);
						waiting.shift()?.(event);
					}
				});
				res.on("end", () => resolveClosed());
				res.on("close", () => resolveClosed());
				const stream: EventStream = {
					statusCode: res.statusCode!,
					events,
					closed,
					next: (timeoutMs = 1000) => new Promise((resolve, reject) => {
						const waiter = (event: SyncEvent) => {
							clearTimeout(timer);
							resolve(event);
						};
						const timer = setTimeout(() => {
							waiting.splice(waiting.indexOf(waiter), 1);
							reject(new Error("No event received"));
						}, timeoutMs);
						waiting.push(waiter);
					}),
					close: () => req.destroy(),
				};
				streams.push(stream);
				resolve(stream);
			});
			req.on("error", reject);
			req.end(body);
		});
	}

	/** Waits until the server registered all streams that were opened so far */
	async function streamsRegistered(count: number) {
		const notifier = syncApp.module.get(SyncNotifier);
		for(let i = 0; i < 100 && notifier.size < count; ++i) {
			await new Promise((resolve) => setTimeout(resolve, 5));
		}
		expect(notifier.size).toBe(count);
	}

	/** Waits shortly and checks that [stream] did not receive an event */
	async function expectNoEvent(stream: EventStream) {
		await expect(stream.next(100)).rejects.toThrow("No event received");
	}

	async function sync(member: Member, updates: Record<string, unknown[]> = {}) {
		const res = await post("/api/sync", { ...member, updates });
		expect(res.success).toBe(true);
		return res.data;
	}

	/** A second device of [member] */
	async function addDevice(member: Member): Promise<Member> {
		const { joinSecret, joinCode } = await syncApp.requestJoin();
		expect((await post("/api/join/search", { ...member, joinCode })).success).toBe(true);
		expect((await post("/api/join/approve", { ...member, joinCode, existingDescription: "device" })).success).toBe(true);
		const res = await post("/api/join/accept", { joinSecret });
		return { userId: member.userId, token: res.data.token };
	}

	async function createTeam(admin: Member): Promise<number> {
		const res = await post("/api/team/createTeam", { ...admin, teamLabel: "Team" });
		expect(res.success).toBe(true);
		return res.data.teamId;
	}

	async function join(admin: Member, member: Member) {
		const { joinCode } = (await post("/api/team/request", member)).data;
		expect((await post("/api/team/search", { ...admin, joinCode })).success).toBe(true);
		expect((await post("/api/team/approve", { ...admin, joinCode })).success).toBe(true);
	}

	it("refuses streams without a valid session", async () => {
		const stream = await openStream({ userId: 999999, token: "invalid" });
		expect(stream.statusCode).toBe(401);
	});

	it("notifies the other devices of the user with the cursor of the change", async () => {
		const device1 = await syncApp.createUser();
		const device2 = await addDevice(device1);
		const stream = await openStream(device2);
		expect(stream.statusCode).toBe(200);
		await streamsRegistered(1);

		const data = await sync(device1, { [PROJECT_TABLE]: [project("p1")] });
		// The device that made the change already has this cursor, so it does not sync again
		expect(await stream.next()).toEqual({ cursor: data.cursor });
	});

	it("does not notify for syncs without changes", async () => {
		const user = await syncApp.createUser();
		const stream = await openStream(user);
		await streamsRegistered(1);

		await sync(user);
		await expectNoEvent(stream);
	});

	it("does not notify other users", async () => {
		const user = await syncApp.createUser();
		const other = await syncApp.createUser();
		const stream = await openStream(other);
		await streamsRegistered(1);

		await sync(user, { [PROJECT_TABLE]: [project("p1")] });
		await expectNoEvent(stream);
	});

	it("sends one event for changes within the same window", async () => {
		syncApp.module.get(SyncNotifier).coalesceMs = 200;
		const user = await syncApp.createUser();
		const stream = await openStream(user);
		await streamsRegistered(1);

		await sync(user, { [PROJECT_TABLE]: [project("p1")] });
		const data = await sync(user, { [PROJECT_TABLE]: [project("p2")] });
		expect(await stream.next()).toEqual({ cursor: data.cursor });
		await expectNoEvent(stream);
		expect(stream.events).toHaveLength(1);
	});

	it("notifies team members about team changes, but not about personal ones", async () => {
		const admin = await syncApp.createUser();
		const member = await syncApp.createUser();
		await createTeam(admin);
		await join(admin, member);
		const stream = await openStream(member);
		await streamsRegistered(1);

		await sync(admin, { [PROJECT_TABLE]: [project("personal")] });
		await expectNoEvent(stream);

		const data = await sync(admin, { [PROJECT_TABLE]: [project("team", { isTeam: true })] });
		expect(await stream.next()).toEqual({ cursor: data.cursor });
	});

	it("tells a user to sync after joining a team and receives the changes of the team afterward", async () => {
		const admin = await syncApp.createUser();
		const member = await syncApp.createUser();
		await createTeam(admin);
		const stream = await openStream(member);
		await streamsRegistered(1);

		await join(admin, member);
		expect(await stream.next()).toEqual({});

		const data = await sync(admin, { [PROJECT_TABLE]: [project("team", { isTeam: true })] });
		expect(await stream.next()).toEqual({ cursor: data.cursor });
	});

	it("tells a member to sync after their permissions changed", async () => {
		const admin = await syncApp.createUser();
		const member = await syncApp.createUser();
		await createTeam(admin);
		await join(admin, member);
		const stream = await openStream(member);
		await streamsRegistered(1);

		const permissions = { readTasks: true };
		expect((await post("/api/team/setPermission", { ...admin, targetUserId: member.userId, permissions })).success).toBe(true);
		expect(await stream.next()).toEqual({});
	});

	it("stops notifying a member that left the team", async () => {
		const admin = await syncApp.createUser();
		const member = await syncApp.createUser();
		await createTeam(admin);
		await join(admin, member);
		const stream = await openStream(member);
		await streamsRegistered(1);

		expect((await post("/api/team/leaveTeam", member)).success).toBe(true);
		expect(await stream.next()).toEqual({});

		await sync(admin, { [PROJECT_TABLE]: [project("team", { isTeam: true })] });
		await expectNoEvent(stream);
	});

	it("closes the stream when its session is deleted", async () => {
		const user = await syncApp.createUser();
		const stream = await openStream(user);
		await streamsRegistered(1);

		expect((await post("/api/session/deleteCurrent", user)).success).toBe(true);
		await stream.closed;
		expect(syncApp.module.get(SyncNotifier).size).toBe(0);
	});

	it("does not tell the other devices to sync when a session is deleted", async () => {
		const device1 = await syncApp.createUser();
		const device2 = await addDevice(device1);
		const stream1 = await openStream(device1);
		const stream2 = await openStream(device2);
		await streamsRegistered(2);

		expect((await post("/api/session/deleteCurrent", device2)).success).toBe(true);
		await stream2.closed;
		await expectNoEvent(stream1);
		await streamsRegistered(1);
	});
});
