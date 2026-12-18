import { Injectable, Logger, OnModuleDestroy } from "@nestjs/common";
import type { Response } from "express";

/** A comment is sent this often, so proxies and clients do not close idle streams */
export const HEARTBEAT_MS = 25_000;
/** Every this many heartbeats, the sessions of all streams are checked again (see {@link ValidateListener}) */
export const REVALIDATE_HEARTBEATS = 12;
/** Events of a stream are collected for this long, so a client receives at most one event per window */
export const COALESCE_MS = 1_000;
/** If a user opens more streams, their oldest one is closed */
export const MAX_STREAMS_PER_USER = 10;

/**
 * Data of a `sync` event. The client syncs if [cursor] is newer than its own cursor (see SyncService.sync),
 * or always if [cursor] is missing (e.g. after the team, permissions or purchase ids of the user changed).
 */
export interface SyncEvent {
	cursor?: number;
}

/**
 * Checks the session of a stream again. Returns the current team of the session, or null if the stream has to be closed
 * (e.g. because the session was deleted or the payment expired).
 */
export type ValidateListener = () => Promise<{ teamId: number | null } | null>;

interface Listener {
	userId: number;
	teamId: number | null;
	res: Response;
	validate: ValidateListener;
	/** The event that is sent at the end of the current window, null if there is nothing to send */
	pending: SyncEvent | null;
	timer: NodeJS.Timeout | null;
}

/** Combines two events of the same window: Events without cursor always cause a sync, so they win */
function mergeEvents(a: SyncEvent | null, b: SyncEvent): SyncEvent {
	if(!a) {
		return b;
	}
	if(a.cursor === undefined || b.cursor === undefined) {
		return {};
	}
	return { cursor: Math.max(a.cursor, b.cursor) };
}

/**
 * Keeps the server-sent event streams of the clients (see SyncController.events) and tells them when they should sync.
 * Events only say that something changed. The data is always loaded with a normal sync, so the stream does not need to
 * know what a client is allowed to see, and a client that missed events only has to sync once after reconnecting.
 *
 * The streams are only kept in memory, which works because the server is a single process (see SyncService.writeTransaction).
 */
@Injectable()
export class SyncNotifier implements OnModuleDestroy {
	private readonly logger = new Logger(SyncNotifier.name);
	private readonly listeners = new Set<Listener>();
	private heartbeatTimer: NodeJS.Timeout | null = null;
	private heartbeats = 0;
	/** See {@link COALESCE_MS}. Can be changed by tests */
	coalesceMs = COALESCE_MS;

	/** Number of open streams */
	get size(): number {
		return this.listeners.size;
	}

	/**
	 * Turns [res] into an event stream for [userId] (part of [teamId]) that stays open until the client disconnects
	 * or [validate] fails.
	 */
	listen(userId: number, teamId: number | null, res: Response, validate: ValidateListener): void {
		const listener: Listener = { userId, teamId, res, validate, pending: null, timer: null };

		res.status(200);
		res.setHeader("Content-Type", "text/event-stream; charset=utf-8");
		// no-transform: proxies must not compress or buffer the stream
		res.setHeader("Cache-Control", "no-cache, no-transform");
		res.setHeader("Connection", "keep-alive");
		// Tells nginx not to buffer the stream
		res.setHeader("X-Accel-Buffering", "no");
		res.flushHeaders();
		res.on("close", () => this.remove(listener));

		this.listeners.add(listener);
		this.limitStreams(userId);
		this.write(listener, ": connected\n\n");
		this.startHeartbeat();
	}

	/** Notifies the streams of [userIds] and of the members of [teamIds] that changes up to [cursor] can be synced */
	notifyChanges(userIds: Iterable<number>, teamIds: Iterable<number>, cursor: number): void {
		const users = new Set(userIds);
		const teams = new Set(teamIds);
		if(!users.size && !teams.size) {
			return;
		}
		for(const listener of this.listeners) {
			if(users.has(listener.userId) || (listener.teamId !== null && teams.has(listener.teamId))) {
				this.enqueue(listener, { cursor });
			}
		}
	}

	/**
	 * Checks the sessions of the streams of [userId] again (see {@link revalidateUser}) and tells the remaining ones to
	 * sync. Called after something changed that the user receives with a sync: its team, permissions or purchase ids.
	 */
	async refreshUser(userId: number): Promise<void> {
		for(const listener of await this.revalidateUser(userId)) {
			this.enqueue(listener, {});
		}
	}

	/**
	 * Checks the sessions of the streams of [userId] again: Streams of deleted or locked sessions are closed and the
	 * team of the others is updated. Does not tell them to sync (e.g. after a session was deleted, which changes nothing
	 * that the other devices receive).
	 * @returns The streams that are still open
	 */
	async revalidateUser(userId: number): Promise<Listener[]> {
		const open: Listener[] = [];
		for(const listener of [...this.listeners].filter((listener) => listener.userId === userId)) {
			if(await this.revalidate(listener)) {
				open.push(listener);
			}
		}
		return open;
	}

	/** Tells all streams of the members of [teamId] to sync (e.g. after the purchase id of the team changed) */
	refreshTeam(teamId: number): void {
		for(const listener of this.listeners) {
			if(listener.teamId === teamId) {
				this.enqueue(listener, {});
			}
		}
	}

	onModuleDestroy(): void {
		for(const listener of [...this.listeners]) {
			this.close(listener);
		}
		this.stopHeartbeat();
	}

	private enqueue(listener: Listener, event: SyncEvent): void {
		listener.pending = mergeEvents(listener.pending, event);
		if(listener.timer) {
			return;
		}
		listener.timer = setTimeout(() => {
			listener.timer = null;
			const pending = listener.pending;
			listener.pending = null;
			if(pending && this.listeners.has(listener)) {
				this.write(listener, `event: sync\ndata: ${JSON.stringify(pending)}\n\n`);
			}
		}, this.coalesceMs);
	}

	/**
	 * Closes the stream if its session is not valid anymore or could not be checked.
	 * Closing a stream that is still valid is harmless: The client opens it again, which checks the session properly
	 * (see SessionGuard).
	 * @returns Whether the stream is still open
	 */
	private async revalidate(listener: Listener): Promise<boolean> {
		let result: Awaited<ReturnType<ValidateListener>> = null;
		try {
			result = await listener.validate();
		}
		catch(e) {
			this.logger.error(`Could not check the session of an event stream of user ${listener.userId}: ${e}`);
		}
		if(!this.listeners.has(listener)) {
			return false;
		}
		if(!result) {
			this.close(listener);
			return false;
		}
		listener.teamId = result.teamId;
		return true;
	}

	private write(listener: Listener, data: string): void {
		const res = listener.res;
		if(res.writableEnded || res.destroyed) {
			this.remove(listener);
			return;
		}
		res.write(data);
		// Defined by the compression middleware, which would otherwise hold the data back
		(res as Response & { flush?: () => void }).flush?.();
	}

	/** Closes the oldest streams of [userId] if it has more than {@link MAX_STREAMS_PER_USER} */
	private limitStreams(userId: number): void {
		const streams = [...this.listeners].filter((listener) => listener.userId === userId);
		for(const listener of streams.slice(0, Math.max(0, streams.length - MAX_STREAMS_PER_USER))) {
			this.close(listener);
		}
	}

	private close(listener: Listener): void {
		this.remove(listener);
		if(!listener.res.writableEnded) {
			listener.res.end();
		}
	}

	private remove(listener: Listener): void {
		if(listener.timer) {
			clearTimeout(listener.timer);
			listener.timer = null;
		}
		this.listeners.delete(listener);
		if(!this.listeners.size) {
			this.stopHeartbeat();
		}
	}

	private startHeartbeat(): void {
		if(this.heartbeatTimer) {
			return;
		}
		this.heartbeatTimer = setInterval(() => this.heartbeat(), HEARTBEAT_MS);
		this.heartbeatTimer.unref();
	}

	private stopHeartbeat(): void {
		if(this.heartbeatTimer) {
			clearInterval(this.heartbeatTimer);
			this.heartbeatTimer = null;
		}
	}

	private heartbeat(): void {
		for(const listener of [...this.listeners]) {
			this.write(listener, ":\n\n");
		}
		if(++this.heartbeats % REVALIDATE_HEARTBEATS === 0) {
			void this.revalidateAll();
		}
	}

	/** One after another, so the database does not receive all checks at once */
	private async revalidateAll(): Promise<void> {
		for(const listener of [...this.listeners]) {
			await this.revalidate(listener);
		}
	}
}
