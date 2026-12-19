import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { createSyncApp } from "./sync-app";
import { PROJECT_TABLE, TASK_TABLE } from "../src/services/sync.service";
import { MAX_SHARE_CHANGES } from "../src/services/share.service";
import { SyncNotifier } from "../src/services/sync-notifier.service";

interface User {
	userId: number;
	token: string;
}

interface Share {
	projectShareId: number;
	projectIdHash: string;
	token: string;
	canCreate: boolean;
	canEdit: boolean;
	canDelete: boolean;
	createdDate: number;
	expires: number | null;
}

const ALL = { canCreate: true, canEdit: true, canDelete: true };

function project(syncIdHash: string, values: Record<string, unknown> = {}) {
	return { id: 1, syncIdHash, lastChange: 1000, name: `Project ${syncIdHash}`, color: 123, ...values };
}

function task(syncIdHash: string, projectId: string, values: Record<string, unknown> = {}) {
	return {
		id: 1,
		syncIdHash,
		lastChange: 1000,
		title: `Task ${syncIdHash}`,
		description: "",
		isDone: false,
		completeDate: null,
		projectId,
		beginDate: null,
		dueDate: null,
		reminderDate: 5000,
		priority: 0,
		sortOrder: 10,
		tags: [],
		assignedTo: 42,
		...values,
	};
}

describe("Project shares (e2e)", () => {
	const syncApp = createSyncApp();
	const post = (path: string, body: object, expectedStatus?: number) => syncApp.post(path, body, expectedStatus);
	let owner: User;

	beforeEach(async () => {
		await syncApp.init();
		owner = await syncApp.createUser();
		await sync(owner, {
			[PROJECT_TABLE]: [project("p1"), project("p2")],
			[TASK_TABLE]: [task("t1", "p1"), task("t2", "p1"), task("other", "p2")],
		});
	});

	afterEach(async () => {
		vi.restoreAllMocks();
		await syncApp.close();
	});

	async function sync(user: User, updates: Record<string, unknown[]> = {}, deletions: unknown[] = []) {
		const res = await post("/api/sync", { ...user, updates, deletions });
		expect(res.success).toBe(true);
		return res.data;
	}

	/** Parsed task payloads of [user] (full sync) */
	async function ownerTasks(user: User = owner): Promise<Record<string, Record<string, unknown>>> {
		const data = await sync(user);
		const tasks = (data.updates[TASK_TABLE] as string[]).map((payload) => JSON.parse(payload));
		return Object.fromEntries(tasks.map((task) => [task.syncIdHash, task]));
	}

	async function createShare(values: Record<string, unknown> = ALL, projectIdHash: string = "p1"): Promise<Share> {
		const res = await post("/api/share/create", { ...owner, projectIdHash, ...values });
		expect(res.success).toBe(true);
		return res.data.share;
	}

	async function change(token: string, updates: unknown[] = [], deletions: unknown[] = [], expectedStatus?: number) {
		return post("/api/share/change", { token, updates, deletions }, expectedStatus);
	}

	describe("managing shares", () => {
		it("should create, list, update and delete shares", async () => {
			const share = await createShare({ canCreate: true, expires: 9_999_999_999_999 });
			expect(share).toEqual({
				projectShareId: expect.any(Number),
				projectIdHash: "p1",
				token: expect.stringMatching(/^[A-Za-z0-9_-]{43}$/),
				canCreate: true,
				canEdit: false,
				canDelete: false,
				createdDate: expect.any(Number),
				expires: 9_999_999_999_999,
			});
			const second = await createShare({});
			expect(second.token).not.toBe(share.token);

			expect((await post("/api/share/list", { ...owner, projectIdHash: "p1" })).data.shares).toEqual([share, second]);
			expect((await post("/api/share/list", { ...owner, projectIdHash: "p2" })).data.shares).toEqual([]);

			const updated = await post("/api/share/update", { ...owner, projectShareId: share.projectShareId, canEdit: true, expires: null });
			expect(updated).toEqual({ success: true, data: { share: { ...share, canEdit: true, expires: null } } });

			expect(await post("/api/share/delete", { ...owner, projectShareId: share.projectShareId })).toEqual({ success: true });
			expect((await post("/api/share/list", { ...owner, projectIdHash: "p1" })).data.shares).toEqual([second]);
			expect((await post("/api/share/load", { token: share.token }, 404)).message).toBe("shareNotFound");
		});

		it("should only share synced personal projects of the user", async () => {
			const other = await syncApp.createUser();
			expect((await post("/api/share/create", { ...other, projectIdHash: "p1" })).message).toBe("projectNotFound");
			expect((await post("/api/share/create", { ...owner, projectIdHash: "unknown" })).message).toBe("projectNotFound");
			expect((await post("/api/share/create", { ...owner, projectIdHash: "p1", expires: "tomorrow" })).message).toBe("invalidShare");
		});

		it("should not let other users see or change shares", async () => {
			const share = await createShare();
			const other = await syncApp.createUser();
			expect((await post("/api/share/list", { ...other, projectIdHash: "p1" })).data.shares).toEqual([]);
			expect((await post("/api/share/update", { ...other, projectShareId: share.projectShareId, canEdit: false })).message).toBe("shareNotFound");
			expect((await post("/api/share/delete", { ...other, projectShareId: share.projectShareId })).message).toBe("shareNotFound");
			expect((await post("/api/share/list", { ...owner, projectIdHash: "p1" })).data.shares).toEqual([share]);
		});

		it("should need a session", async () => {
			expect(await post("/api/share/create", { userId: 1, token: "invalid", projectIdHash: "p1" }, 401))
				.toEqual({ success: false, message: "errorNoPermission" });
		});
	});

	describe("loading", () => {
		it("should return the project, the permissions and the tasks of the project", async () => {
			const share = await createShare({ canEdit: true });
			const res = await post("/api/share/load", { token: share.token });
			expect(res.success).toBe(true);
			expect(res.data.permissions).toEqual({ canCreate: false, canEdit: true, canDelete: false });
			expect(JSON.parse(res.data.project)).toMatchObject(project("p1"));
			const tasks = res.data.tasks.map(({ payload }: { payload: string }) => JSON.parse(payload));
			expect(tasks).toEqual([
				{ ...task("t1", "p1"), userId: owner.userId, isTeam: false },
				{ ...task("t2", "p1"), userId: owner.userId, isTeam: false },
			]);
		});

		it("should refuse unknown and expired tokens", async () => {
			const notFound = { success: false, message: "shareNotFound" };
			expect(await post("/api/share/load", { token: "unknown" }, 404)).toEqual(notFound);
			expect(await post("/api/share/load", {}, 404)).toEqual(notFound);
			expect(await post("/api/share/load", { token: 5 }, 404)).toEqual(notFound);

			const share = await createShare({ ...ALL, expires: Date.now() - 1 });
			const expired = { success: false, message: "shareExpired" };
			expect(await post("/api/share/load", { token: share.token }, 410)).toEqual(expired);
			expect(await change(share.token, [task("t1", "p1", { lastChange: 2000 })], [], 410)).toEqual(expired);

			// Extending the share makes the link work again
			await post("/api/share/update", { ...owner, projectShareId: share.projectShareId, expires: null });
			expect((await post("/api/share/load", { token: share.token })).success).toBe(true);
		});
	});

	describe("changing", () => {
		it("should change tasks for the owner", async () => {
			const share = await createShare();
			expect(await change(share.token, [task("t1", "p1", { title: "Renamed", lastChange: 2000 })])).toEqual({ success: true });
			expect((await ownerTasks()).t1).toEqual({ ...task("t1", "p1", { title: "Renamed", lastChange: 2000 }), userId: owner.userId, isTeam: false });
		});

		it("should create tasks for the owner", async () => {
			const share = await createShare();
			expect(await change(share.token, [task("new", "p1", { lastChange: 2000 })])).toEqual({ success: true });
			expect((await ownerTasks()).new).toEqual({ ...task("new", "p1", { lastChange: 2000 }), userId: owner.userId, isTeam: false });
			const loaded = (await post("/api/share/load", { token: share.token })).data.tasks;
			expect(loaded.map(({ payload }: { payload: string }) => JSON.parse(payload).syncIdHash)).toEqual(["t1", "t2", "new"]);
		});

		it("should keep tasks in the project of the share", async () => {
			const share = await createShare();
			await change(share.token, [
				task("t1", "p1", { projectId: "p2", lastChange: 2000 }),
				task("new", "p2", { lastChange: 2000 }),
				{ ...task("noProject", "p1", { lastChange: 2000 }), projectId: undefined },
			]);
			const tasks = await ownerTasks();
			expect(tasks.t1.projectId).toBe("p1");
			expect(tasks.new.projectId).toBe("p1");
			expect(tasks.noProject.projectId).toBe("p1");
		});

		it("should delete tasks for the owner", async () => {
			const share = await createShare();
			expect(await change(share.token, [], [{ syncIdHash: "t2" }])).toEqual({ success: true });

			const data = await sync(owner);
			expect(data.deletions).toEqual([expect.objectContaining({ syncIdHash: "t2", tableName: TASK_TABLE })]);
			expect(Object.keys(await ownerTasks())).not.toContain("t2");
		});

		it("should notify the devices of the owner", async () => {
			const share = await createShare();
			const notify = vi.spyOn(syncApp.module.get(SyncNotifier), "notifyChanges");
			await change(share.token, [task("t1", "p1", { title: "Renamed", lastChange: 2000 })]);
			expect(notify).toHaveBeenCalledWith(new Set([owner.userId]), new Set(), expect.any(Number));
		});

		it("should respect the permissions of the share", async () => {
			const readOnly = await createShare({});
			const refused = { success: false, message: "errorNoEntryPermission" };
			expect(await change(readOnly.token, [task("t1", "p1", { title: "Hijacked", lastChange: 2000 })])).toEqual(refused);
			expect(await change(readOnly.token, [task("new", "p1", { lastChange: 2000 })])).toEqual(refused);
			expect(await change(readOnly.token, [], [{ syncIdHash: "t1" }])).toEqual(refused);

			const tasks = await ownerTasks();
			expect(tasks.t1.title).toBe("Task t1");
			expect(tasks.new).toBeUndefined();
		});

		it("should write nothing if one of the changes is refused", async () => {
			const share = await createShare({ canEdit: true });
			const res = await change(share.token, [task("t1", "p1", { title: "Renamed", lastChange: 2000 })], [{ syncIdHash: "t2" }]);
			expect(res.message).toBe("errorNoEntryPermission");
			const tasks = await ownerTasks();
			expect(tasks.t1.title).toBe("Task t1");
			expect(tasks.t2).toBeDefined();
		});

		it("should not reach tasks of other projects", async () => {
			const share = await createShare();
			expect((await change(share.token, [task("other", "p1", { title: "Hijacked", lastChange: 2000 })])).message)
				.toBe("errorNoEntryPermission");
			// Deleting it is ignored, since it is not part of the project
			expect(await change(share.token, [], [{ syncIdHash: "other" }])).toEqual({ success: true });

			expect((await ownerTasks()).other).toMatchObject({ title: "Task other", projectId: "p2" });
		});

		it("should refuse too many changes", async () => {
			const share = await createShare();
			const tooMany = Array.from({ length: MAX_SHARE_CHANGES + 1 }, (_, i) => ({ syncIdHash: `t${i}` }));
			expect(await change(share.token, [], tooMany)).toEqual({ success: false, message: "invalidTask" });
			expect(await post("/api/share/change", { token: share.token, updates: "t1" })).toEqual({ success: false, message: "invalidTask" });
		});
	});

	describe("cleanup", () => {
		it("should delete the shares of a deleted project", async () => {
			const share = await createShare();
			await sync(owner, {}, [{ syncIdHash: "p1", table: PROJECT_TABLE, deleteDate: 2000 }]);
			expect((await post("/api/share/load", { token: share.token }, 404)).message).toBe("shareNotFound");
			expect((await post("/api/share/list", { ...owner, projectIdHash: "p1" })).data.shares).toEqual([]);
		});

		it("should delete the shares of a project that is moved into the team", async () => {
			const share = await createShare();
			expect((await post("/api/team/createTeam", { ...owner, teamLabel: "Team" })).success).toBe(true);
			await sync(owner, { [PROJECT_TABLE]: [project("p1", { isTeam: true, lastChange: 2000 })] });
			expect((await post("/api/share/load", { token: share.token }, 404)).message).toBe("shareNotFound");
		});

		it("should delete the shares of a deleted user", async () => {
			const share = await createShare();
			await syncApp.db.deleteFrom("User").where("userId", "=", owner.userId).execute();
			expect((await post("/api/share/load", { token: share.token }, 404)).message).toBe("shareNotFound");
		});
	});
});
