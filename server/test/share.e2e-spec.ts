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
	shareId: number;
	shareType: string;
	entryIdHash: string;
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

describe("Shares (e2e)", () => {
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

	async function createShare(values: Record<string, unknown> = ALL, entryIdHash: string = "p1", shareType: string = "project"): Promise<Share> {
		const res = await post("/api/share/create", { ...owner, shareType, entryIdHash, ...values });
		expect(res.success).toBe(true);
		return res.data.share;
	}

	async function createTaskShare(values: Record<string, unknown> = ALL, entryIdHash: string = "t1"): Promise<Share> {
		return createShare(values, entryIdHash, "task");
	}

	async function list(entryIdHash: string, shareType: string = "project", user: User = owner): Promise<Share[]> {
		const res = await post("/api/share/list", { ...user, shareType, entryIdHash });
		expect(res.success).toBe(true);
		return res.data.shares;
	}

	async function change(token: string, updates: unknown[] = [], deletions: unknown[] = [], expectedStatus?: number) {
		return post("/api/share/change", { token, updates, deletions }, expectedStatus);
	}

	describe("managing shares", () => {
		it("should create, list, update and delete shares", async () => {
			const share = await createShare({ canCreate: true, expires: 9_999_999_999_999 });
			expect(share).toEqual({
				shareId: expect.any(Number),
				shareType: "project",
				entryIdHash: "p1",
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

			expect(await list("p1")).toEqual([share, second]);
			expect(await list("p2")).toEqual([]);

			const updated = await post("/api/share/update", { ...owner, shareId: share.shareId, canEdit: true, expires: null });
			expect(updated).toEqual({ success: true, data: { share: { ...share, canEdit: true, expires: null } } });

			expect(await post("/api/share/delete", { ...owner, shareId: share.shareId })).toEqual({ success: true });
			expect(await list("p1")).toEqual([second]);
			expect((await post("/api/share/load", { token: share.token }, 404)).message).toBe("shareNotFound");
		});

		it("should only share synced personal projects of the user", async () => {
			const other = await syncApp.createUser();
			const create = async (body: object) => (await post("/api/share/create", body)).message;
			expect(await create({ ...other, shareType: "project", entryIdHash: "p1" })).toBe("projectNotFound");
			expect(await create({ ...owner, shareType: "project", entryIdHash: "unknown" })).toBe("projectNotFound");
			// A task is not a project
			expect(await create({ ...owner, shareType: "project", entryIdHash: "t1" })).toBe("projectNotFound");
			expect(await create({ ...owner, shareType: "project", entryIdHash: "p1", expires: "tomorrow" })).toBe("invalidShare");
			expect(await create({ ...owner, entryIdHash: "p1" })).toBe("invalidShare");
			expect(await create({ ...owner, shareType: "timeblock", entryIdHash: "p1" })).toBe("invalidShare");
			expect(await create({ ...owner, shareType: "project" })).toBe("invalidShare");
			expect((await post("/api/share/list", { ...owner, shareType: "unknown", entryIdHash: "p1" })).message).toBe("invalidShare");
		});

		it("should not let other users see or change shares", async () => {
			const share = await createShare();
			const other = await syncApp.createUser();
			expect(await list("p1", "project", other)).toEqual([]);
			expect((await post("/api/share/update", { ...other, shareId: share.shareId, canEdit: false })).message).toBe("shareNotFound");
			expect((await post("/api/share/delete", { ...other, shareId: share.shareId })).message).toBe("shareNotFound");
			expect(await list("p1")).toEqual([share]);
		});

		it("should need a session", async () => {
			expect(await post("/api/share/create", { userId: 1, token: "invalid", shareType: "project", entryIdHash: "p1" }, 401))
				.toEqual({ success: false, message: "errorNoPermission" });
		});
	});

	describe("loading", () => {
		it("should return the project, the permissions and the tasks of the project", async () => {
			const share = await createShare({ canEdit: true });
			const res = await post("/api/share/load", { token: share.token });
			expect(res.success).toBe(true);
			expect(res.data.shareType).toBe("project");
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
			await post("/api/share/update", { ...owner, shareId: share.shareId, expires: null });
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

	describe("shares of tasks", () => {
		it("should be managed separately from the shares of projects", async () => {
			const projectShare = await createShare();
			const share = await createTaskShare({ ...ALL, expires: 9_999_999_999_999 });
			expect(share).toEqual({
				shareId: expect.any(Number),
				shareType: "task",
				entryIdHash: "t1",
				projectIdHash: "p1",
				token: expect.stringMatching(/^[A-Za-z0-9_-]{43}$/),
				// Tasks can neither be created nor deleted through the share of a task
				canCreate: false,
				canEdit: true,
				canDelete: false,
				createdDate: expect.any(Number),
				expires: 9_999_999_999_999,
			});
			expect(await list("t1", "task")).toEqual([share]);
			expect(await list("p1")).toEqual([projectShare]);
			expect(await list("p1", "task")).toEqual([]);

			const updated = await post("/api/share/update", { ...owner, shareId: share.shareId, canCreate: true, canEdit: false, canDelete: true });
			expect(updated.data.share).toEqual({ ...share, canEdit: false });
		});

		it("should only share synced personal tasks of the user", async () => {
			const other = await syncApp.createUser();
			const create = async (body: object) => (await post("/api/share/create", body)).message;
			expect(await create({ ...other, shareType: "task", entryIdHash: "t1" })).toBe("taskNotFound");
			expect(await create({ ...owner, shareType: "task", entryIdHash: "unknown" })).toBe("taskNotFound");
			// A project is not a task
			expect(await create({ ...owner, shareType: "task", entryIdHash: "p1" })).toBe("taskNotFound");
		});

		it("should only load the task, without its project", async () => {
			const share = await createTaskShare({ canEdit: true });
			const res = await post("/api/share/load", { token: share.token });
			expect(res).toEqual({
				success: true,
				data: {
					shareType: "task",
					permissions: { canCreate: false, canEdit: true, canDelete: false },
					tasks: [{ payload: expect.any(String) }],
				},
			});
			expect(JSON.parse(res.data.tasks[0].payload)).toEqual({ ...task("t1", "p1"), userId: owner.userId, isTeam: false });
		});

		it("should follow the task into another project", async () => {
			const share = await createTaskShare();
			await sync(owner, { [TASK_TABLE]: [task("t1", "p2", { lastChange: 2000 })] });
			const res = await post("/api/share/load", { token: share.token });
			expect(JSON.parse(res.data.tasks[0].payload).projectId).toBe("p2");

			expect(await change(share.token, [task("t1", "p1", { title: "Renamed", lastChange: 3000 })])).toEqual({ success: true });
			// The task can not be moved through the share
			expect((await ownerTasks()).t1).toMatchObject({ title: "Renamed", projectId: "p2" });
		});

		it("should change the task for the owner", async () => {
			const share = await createTaskShare();
			expect(await change(share.token, [task("t1", "p1", { title: "Renamed", lastChange: 2000 })])).toEqual({ success: true });
			expect((await ownerTasks()).t1).toEqual({ ...task("t1", "p1", { title: "Renamed", lastChange: 2000 }), userId: owner.userId, isTeam: false });
		});

		it("should never delete the task", async () => {
			const share = await createTaskShare();
			expect((await post("/api/share/load", { token: share.token })).data.permissions.canDelete).toBe(false);
			// Also if the share was stored with the permission
			await syncApp.db.updateTable("Shares").set({ canDelete: true }).where("shareId", "=", share.shareId).execute();
			expect((await post("/api/share/load", { token: share.token })).data.permissions.canDelete).toBe(false);

			const refused = { success: false, message: "errorNoEntryPermission" };
			expect(await change(share.token, [], [{ syncIdHash: "t1" }])).toEqual(refused);
			expect(await change(share.token, [], [{ syncIdHash: "t2" }])).toEqual(refused);
			expect(Object.keys(await ownerTasks())).toEqual(expect.arrayContaining(["t1", "t2"]));
		});

		it("should not reach other tasks", async () => {
			const share = await createTaskShare();
			const refused = { success: false, message: "errorNoEntryPermission" };
			// Tasks of the same project, of other projects and new tasks
			expect(await change(share.token, [task("t2", "p1", { title: "Hijacked", lastChange: 2000 })])).toEqual(refused);
			expect(await change(share.token, [task("other", "p2", { title: "Hijacked", lastChange: 2000 })])).toEqual(refused);
			expect(await change(share.token, [task("new", "p1", { lastChange: 2000 })])).toEqual(refused);

			const tasks = await ownerTasks();
			expect(tasks.t2.title).toBe("Task t2");
			expect(tasks.other.title).toBe("Task other");
			expect(tasks.new).toBeUndefined();
		});

		it("should respect the permissions of the share", async () => {
			const readOnly = await createTaskShare({});
			const refused = { success: false, message: "errorNoEntryPermission" };
			expect(await change(readOnly.token, [task("t1", "p1", { title: "Hijacked", lastChange: 2000 })])).toEqual(refused);
			expect((await ownerTasks()).t1.title).toBe("Task t1");
		});
	});

	describe("cleanup", () => {
		it("should delete the shares of a deleted task", async () => {
			const share = await createTaskShare();
			const otherShare = await createTaskShare(ALL, "t2");
			await sync(owner, {}, [{ syncIdHash: "t1", table: TASK_TABLE, deleteDate: 2000 }]);
			expect((await post("/api/share/load", { token: share.token }, 404)).message).toBe("shareNotFound");
			expect(await list("t1", "task")).toEqual([]);
			expect(await list("t2", "task")).toEqual([otherShare]);
		});

		it("should delete the shares of the tasks of a deleted project", async () => {
			const share = await createTaskShare();
			const otherShare = await createTaskShare(ALL, "other");
			await sync(owner, {}, [{ syncIdHash: "p1", table: PROJECT_TABLE, deleteDate: 2000 }]);
			expect(await list("t1", "task")).toEqual([]);
			expect((await post("/api/share/load", { token: share.token }, 404)).message).toBe("shareNotFound");
			expect(await list("other", "task")).toEqual([otherShare]);
		});

		it("should delete the shares of a task with the project it was moved into", async () => {
			const share = await createTaskShare();
			await sync(owner, { [TASK_TABLE]: [task("t1", "p2", { lastChange: 2000 })] });
			expect((await list("t1", "task"))[0].projectIdHash).toBe("p2");

			// Not deleted with its previous project
			await sync(owner, {}, [{ syncIdHash: "p1", table: PROJECT_TABLE, deleteDate: 3000 }]);
			expect(await list("t1", "task")).toEqual([{ ...share, projectIdHash: "p2" }]);

			await sync(owner, {}, [{ syncIdHash: "p2", table: PROJECT_TABLE, deleteDate: 4000 }]);
			expect(await list("t1", "task")).toEqual([]);
		});

		it("should delete the shares of a task that is moved into the team", async () => {
			const share = await createTaskShare();
			expect((await post("/api/team/createTeam", { ...owner, teamLabel: "Team" })).success).toBe(true);
			await sync(owner, { [TASK_TABLE]: [task("t1", "p1", { isTeam: true, lastChange: 2000 })] });
			expect((await post("/api/share/load", { token: share.token }, 404)).message).toBe("shareNotFound");
		});

		it("should delete the shares of a deleted project", async () => {
			const share = await createShare();
			await sync(owner, {}, [{ syncIdHash: "p1", table: PROJECT_TABLE, deleteDate: 2000 }]);
			expect((await post("/api/share/load", { token: share.token }, 404)).message).toBe("shareNotFound");
			expect(await list("p1")).toEqual([]);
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
