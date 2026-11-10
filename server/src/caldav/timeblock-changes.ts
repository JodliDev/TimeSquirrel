import { createHash } from "node:crypto";
import { Kysely, Transaction } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import type { DeletionEntry, SyncChanges, SyncPayload } from "../sync.service";
import { CalDavError, isMergedOverride, ParsedEvent, TIMEBLOCK_TABLE, TimeblockPayload } from "./timeblock-ics";

type Database = Kysely<KyselyDatabase> | Transaction<KyselyDatabase>;

/** Same as `deriveSyncIdHash()` of the client (see `client/lib/methods.dart`) */
export function deriveSyncIdHash(parentSyncIdHash: string, key: string): string {
	return createHash("sha256").update(`${parentSyncIdHash}|${key}`).digest("hex");
}

/** Collects timeblock changes in the format the client sends them */
class TimeblockChanges {
	private readonly updates: SyncPayload[] = [];
	private readonly deletions: DeletionEntry[] = [];
	private readonly now = Date.now();

	/** Adds the timeblock [syncIdHash] with the values of [existing] (if it exists) replaced by [values] */
	update(syncIdHash: string, existing: TimeblockPayload | undefined, values: Partial<TimeblockPayload>): void {
		this.updates.push({
			// The client needs an id, but replaces it with its own
			id: 0,
			...existing,
			...values,
			syncIdHash,
			// Changes are only applied if they are newer than the existing entry (whose lastChange might be in the future)
			lastChange: Math.max(this.now, (existing?.lastChange ?? 0) + 1),
		});
	}

	delete(syncIdHash: string): void {
		this.deletions.push({ syncIdHash, table: TIMEBLOCK_TABLE, deleteDate: this.now });
	}

	get result(): SyncChanges {
		return { updates: { [TIMEBLOCK_TABLE]: this.updates }, deletions: this.deletions };
	}
}

/** Same as `_setExceptionDate()` of the client (see `client/lib/database/timeblock/timeblock_dao.dart`) */
function setExceptionDate(dates: string[], date: string, isException: boolean): string[] {
	const withoutDay = dates.filter(existing => existing !== date);
	return isException ? [...withoutDay, date] : withoutDay;
}

async function loadTimeblocks(db: Database, userId: number, syncIdHashes: string[]): Promise<TimeblockPayload[]> {
	if(syncIdHashes.length === 0) {
		return [];
	}
	const rows = await db
		.selectFrom("SyncEntry")
		.select("payload")
		.where("userId", "=", userId)
		.where("tableName", "=", TIMEBLOCK_TABLE)
		.where("syncIdHash", "in", syncIdHashes)
		.execute();
	return rows.map(row => JSON.parse(row.payload) as TimeblockPayload);
}

async function loadOverrides(db: Database, userId: number, syncIdHash: string): Promise<TimeblockPayload[]> {
	const rows = await db
		.selectFrom("SyncEntry")
		.select("payload")
		.where("userId", "=", userId)
		.where("tableName", "=", TIMEBLOCK_TABLE)
		.where("overrideFor", "=", syncIdHash)
		.execute();
	return rows.map(row => JSON.parse(row.payload) as TimeblockPayload);
}

/**
 * An event that is a single changed occurrence of a recurring timeblock of another project.
 * Like in the client, the recurring timeblock excludes the day of the override if they have different projects.
 */
async function collectOverrideChanges(
	db: Database,
	userId: number,
	existing: TimeblockPayload,
	projectIdHash: string,
	event: ParsedEvent,
	changes: TimeblockChanges
): Promise<void> {
	if(event.main.recurrence !== "none") {
		throw new CalDavError(403, "Single occurrences of a recurring event cannot recur");
	}
	changes.update(existing.syncIdHash, existing, { ...event.main, projectId: projectIdHash, overrideFor: existing.overrideFor });

	const [parent] = await loadTimeblocks(db, userId, [existing.overrideFor!]);
	if(!parent) {
		return;
	}
	const parentExceptions = parent.exceptionDates ?? [];
	const exceptionDates = setExceptionDate(parentExceptions, event.main.date, parent.projectId !== projectIdHash);
	if(exceptionDates.length !== parentExceptions.length || !exceptionDates.every(date => parentExceptions.includes(date))) {
		changes.update(parent.syncIdHash, parent, { exceptionDates });
	}
}

/**
 * Converts the CalDav [event] (that was written into the calendar [projectIdHash] with the event id [syncIdHash])
 * into the timeblock changes needed to represent it (see {@link generateTimeblockIcs} for the opposite direction):
 * - The event itself is the main timeblock.
 * - Occurrences that were changed on the same day are overrides of the main timeblock.
 * - Occurrences that were moved to another day are excluded and become separate timeblocks.
 * - Existing overrides that were part of the event but are not anymore are deleted.
 * If the timeblock exists in another project, it is moved into [projectIdHash].
 */
export async function collectEventChanges(
	db: Database,
	userId: number,
	syncIdHash: string,
	projectIdHash: string,
	event: ParsedEvent
): Promise<SyncChanges> {
	const existingEntry = await db
		.selectFrom("SyncEntry")
		.select(["tableName", "payload"])
		.where("userId", "=", userId)
		.where("syncIdHash", "=", syncIdHash)
		.executeTakeFirst();
	if(existingEntry && existingEntry.tableName !== TIMEBLOCK_TABLE) {
		throw new CalDavError(409, "The event id is already in use");
	}
	const existing = existingEntry && JSON.parse(existingEntry.payload) as TimeblockPayload;
	const changes = new TimeblockChanges();

	if(existing?.overrideFor) {
		await collectOverrideChanges(db, userId, existing, projectIdHash, event, changes);
		return changes.result;
	}

	changes.update(syncIdHash, existing, { ...event.main, projectId: projectIdHash, overrideFor: null });

	const overrides = await loadOverrides(db, userId, syncIdHash);
	const keptOverrides = new Set<string>();
	for(const { recurrenceDate, timeblock } of event.overrides) {
		const override = overrides.find(override => override.date === recurrenceDate);
		const overrideHash = override?.syncIdHash ?? deriveSyncIdHash(syncIdHash, recurrenceDate);
		keptOverrides.add(overrideHash);
		changes.update(overrideHash, override, { ...timeblock, projectId: projectIdHash, overrideFor: syncIdHash });
	}

	const movedHashes = event.movedOccurrences.map(({ recurrenceDate }) => deriveSyncIdHash(syncIdHash, recurrenceDate));
	const existingMoved = await loadTimeblocks(db, userId, movedHashes);
	event.movedOccurrences.forEach(({ timeblock }, index) => {
		const movedHash = movedHashes[index];
		keptOverrides.add(movedHash);
		const moved = existingMoved.find(entry => entry.syncIdHash === movedHash);
		changes.update(movedHash, moved, { ...timeblock, projectId: projectIdHash, overrideFor: null });
	});

	for(const override of overrides) {
		if(existing && isMergedOverride(existing, override) && !keptOverrides.has(override.syncIdHash)) {
			changes.delete(override.syncIdHash);
		}
	}
	return changes.result;
}

/** Deletes the timeblock [syncIdHash] and (like the client) all its overrides */
export async function collectEventDeletion(db: Database, userId: number, syncIdHash: string): Promise<SyncChanges> {
	const changes = new TimeblockChanges();
	changes.delete(syncIdHash);
	for(const override of await loadOverrides(db, userId, syncIdHash)) {
		changes.delete(override.syncIdHash);
	}
	return changes.result;
}
