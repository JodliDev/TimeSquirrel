import { describe, it, expect } from "vitest";
import { Kysely } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { CalDavService, TOMBSTONE_RETENTION } from "./caldav.service";
import { CalDavSourceService } from "./caldav-source.service";

describe("CalDavService.isSyncTokenValid", () => {
	const service = new CalDavService({} as Kysely<KyselyDatabase>, {} as CalDavSourceService);
	const now = Date.now();

	it("should accept tokens whose tombstones are still kept", () => {
		expect(service.isSyncTokenValid(now - 1000, now)).toBe(true);
	});

	it("should only accept older tokens if the calendar did not change since", () => {
		const old = now - TOMBSTONE_RETENTION - 1000;
		expect(service.isSyncTokenValid(old, old)).toBe(true);
		expect(service.isSyncTokenValid(old, now)).toBe(false);
	});
});
