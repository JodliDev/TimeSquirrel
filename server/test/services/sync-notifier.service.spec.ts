import { afterEach, describe, expect, it } from "vitest";
import { EventEmitter } from "node:events";
import type { Response } from "express";
import { SyncNotifier, ValidateListener } from "../../src/services/sync-notifier.service";

/** The parts of a Response that the SyncNotifier uses */
class FakeResponse extends EventEmitter {
	writableEnded = false;
	destroyed = false;
	written: string[] = [];
	status() {
		return this;
	}
	setHeader() {}
	flushHeaders() {}
	write(data: string) {
		this.written.push(data);
		return true;
	}
	end() {
		this.writableEnded = true;
		this.emit("close");
	}
}

describe("SyncNotifier", () => {
	const notifier = new SyncNotifier();

	afterEach(() => notifier.onModuleDestroy());

	function listen(validate: ValidateListener) {
		const res = new FakeResponse();
		notifier.listen(1, null, res as unknown as Response, validate);
		return res;
	}

	it("closes streams whose session is not valid anymore", async () => {
		const res = listen(async () => null);
		await notifier.revalidateUser(1);
		expect(res.writableEnded).toBe(true);
		expect(notifier.size).toBe(0);
	});

	it("closes streams whose session could not be checked", async () => {
		const res = listen(async () => {
			throw new Error("database error");
		});
		await notifier.refreshUser(1);
		expect(res.writableEnded).toBe(true);
		expect(notifier.size).toBe(0);
	});

	it("keeps streams with a valid session", async () => {
		const res = listen(async () => ({ teamId: null }));
		expect(await notifier.revalidateUser(1)).toHaveLength(1);
		expect(res.writableEnded).toBe(false);
	});
});
