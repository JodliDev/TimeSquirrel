import { Kysely, Transaction } from "kysely";
import { KyselyDatabase } from "../database/definitions";
import { DeletionEntry, SyncChanges, SyncPayload, TIMEBLOCK_TABLE } from "../services/sync.service";
import { ParsedEvent, ParsedTimeblock, TimeblockPayload } from "./timeblock-ics";
import { CalDavError } from "./ics";
import { deriveSyncIdHash } from "../services/caldav.service";
import { SyncEntry } from "../database/tables/SyncEntry";
import { inScope, UserScope } from "../auth/scope";

type Database = Kysely<KyselyDatabase> | Transaction<KyselyDatabase>;



/** Collects timeblock changes in the format the client sends them */
class TimeblockChanges {
	private readonly updates: SyncPayload[] = [];
	private readonly deletions: DeletionEntry[] = [];
	private readonly now = Date.now();

	private readonly isTeam: boolean;

	/** @param isTeam Whether the timeblocks belong to a team project */
	constructor(isTeam: boolean = false) {
		this.isTeam = isTeam;
	}

	/** Adds the timeblock [syncIdHash] with the values of [existing] (if it exists) replaced by [values] */
	update(parsed: ParsedTimeblock, syncIdHash: string, projectId: string, existingPayload?: TimeblockPayload): void {
		this.updates.push({
			...existingPayload,
			// The client needs an id, but replaces it with its own
			id: 0,
			projectId: projectId,
			isTeam: this.isTeam,
			syncIdHash: syncIdHash,
			lastChange: this.now,
			...parsed,
		} as TimeblockPayload);
	}

	delete(syncIdHash: string): void {
		this.deletions.push({ syncIdHash, table: TIMEBLOCK_TABLE, deleteDate: this.now });
	}

	get result(): SyncChanges {
		return { updates: { [TIMEBLOCK_TABLE]: this.updates }, deletions: this.deletions };
	}
}

async function loadOverrideSyncIdHashes(db: Database, scope: UserScope, syncIdHash: string): Promise<Pick<SyncEntry, "syncIdHash">[]> {
	return await db
		.selectFrom("SyncEntry")
		.select("syncIdHash")
		.where(inScope(scope))
		.where("tableName", "=", TIMEBLOCK_TABLE)
		.where("overrideFor", "=", syncIdHash)
		.execute();
}


/**
 * Converts the CalDav [event] (that was written into the calendar [projectIdHash] with the event id [syncIdHash])
 * into the timeblock changes needed to represent it (see {@link generateTimeblockIcs} for the opposite direction):
 * - The event itself is the main timeblock.
 * - Occurrences that were changed on the same day are overrides of the main timeblock.
 * - Occurrences that were moved to another day are excluded and become separate timeblocks.
 * - Existing overrides that were part of the event but are not anymore are deleted.
 * If the timeblock exists in another project, it is moved into [projectIdHash].
 * Entries of other team members are included (changes the user is not allowed to do are rejected by SyncService).
 * @param db
 * @param scope
 * @param syncIdHash
 * @param projectIdHash
 * @param isTeam Whether [projectIdHash] is a team project
 * @param event
 */
export async function collectEventChanges(
	db: Database,
	scope: UserScope,
	syncIdHash: string,
	projectIdHash: string,
	isTeam: boolean,
	event: ParsedEvent
): Promise<SyncChanges> {
	const existingEntry = await db
		.selectFrom("SyncEntry")
		.select(["tableName", "overrideFor", "payload"])
		.where(inScope(scope))
		.where("syncIdHash", "=", syncIdHash)
		.executeTakeFirst();
	if(existingEntry && existingEntry.tableName !== TIMEBLOCK_TABLE) {
		throw new CalDavError(409, "The event id is already in use");
	}
	const changes = new TimeblockChanges(isTeam);
	
	const existingPayload = existingEntry ? JSON.parse(existingEntry?.payload) as TimeblockPayload : undefined;
	if(existingEntry?.overrideFor) { // This is an override for an event in another project
		if(event.main.recurrence !== "none") {
			throw new CalDavError(403, "Single occurrences of a recurring event cannot recur");
		}
		changes.update(event.main, syncIdHash, projectIdHash, existingPayload);
		return changes.result;
	}
	
	changes.update(event.main, syncIdHash, projectIdHash, existingPayload);
	
	const overrides = await db
		.selectFrom("SyncEntry")
		.select(["syncIdHash", "payload"])
		.where(inScope(scope))
		.where("tableName", "=", TIMEBLOCK_TABLE)
		.where("overrideFor", "=", syncIdHash)
		.execute();
	const existingOverrides: Record<string, TimeblockPayload> = {};
	for(const override of overrides) {
		existingOverrides[override.syncIdHash] = JSON.parse(override.payload) as TimeblockPayload;
	}
	
	for(const { recurrenceDate, timeblock } of event.overrides) {
		// deriveSyncIdHash() needs to result in the same hash as the client. Otherwise, we are into trouble!
		const overrideHash = deriveSyncIdHash(syncIdHash, recurrenceDate);
		changes.update(timeblock, overrideHash, projectIdHash, existingOverrides[overrideHash] ?? {overrideFor: syncIdHash});
		delete existingOverrides[overrideHash];
	}
	
	// Only deleted overrides are now left in the Map
	for(const hash in existingOverrides) {
		changes.delete(hash);
	}
	return changes.result;
}

/** Deletes the timeblock [syncIdHash] and (like the client) all its overrides */
export async function collectEventDeletion(db: Database, scope: UserScope, syncIdHash: string): Promise<SyncChanges> {
	const changes = new TimeblockChanges();
	changes.delete(syncIdHash);
	const overrides = await loadOverrideSyncIdHashes(db, scope, syncIdHash);
	
	for(const override of overrides) {
		changes.delete(override.syncIdHash);
	}
	return changes.result;
}
