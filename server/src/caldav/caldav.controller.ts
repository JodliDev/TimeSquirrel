import { All, Controller, Inject, Req, Res } from "@nestjs/common";
import type { Request, Response } from "express";
import { CalDavLogin, UserService } from "../user.service";
import { CalDavEntryInfo, CalDavService } from "./caldav.service";
import {
	errorDocument,
	escapeXml,
	findChild,
	findDescendant,
	multistatus,
	NS_CALDAV,
	NS_CALENDARSERVER,
	NS_DAV,
	parseXml,
	PropName,
	propResponse,
	PropValues,
	statusResponse,
	XmlElement,
} from "./caldav-xml";

export const CALDAV_PATH = "/caldav/";
const CALENDAR_NAME = "timeblocks";
const SYNC_TOKEN_PREFIX = "urn:timesquirrel:sync:";
const MAX_BODY_SIZE = 1024 * 1024;
const READ_ONLY_METHODS = ["PUT", "DELETE", "POST", "PROPPATCH", "MKCOL", "MKCALENDAR", "COPY", "MOVE", "LOCK", "UNLOCK"];

type Target =
	| { kind: "root" }
	| { kind: "principal" }
	| { kind: "calendar" }
	| { kind: "event"; syncIdHash: string };

interface RequestContext {
	login: CalDavLogin;
	// Lazily loaded, see getSyncToken()
	syncToken?: number;
}

class BadRequestError extends Error {}

const ALLPROP: PropName[] = [
	{ ns: NS_DAV, name: "resourcetype" },
	{ ns: NS_DAV, name: "displayname" },
	{ ns: NS_DAV, name: "getetag" },
	{ ns: NS_DAV, name: "getcontenttype" },
	{ ns: NS_DAV, name: "sync-token" },
	{ ns: NS_CALENDARSERVER, name: "getctag" },
];
const DEFAULT_REPORT_PROPS: PropName[] = [
	{ ns: NS_DAV, name: "getetag" },
	{ ns: NS_CALDAV, name: "calendar-data" },
];

/**
 * Answers OPTIONS requests for CalDAV. Needs to run before the CORS middleware, which would answer all OPTIONS requests itself.
 */
export function sendCalDavOptions(res: Response): void {
	res.set({
		DAV: "1, 3, calendar-access",
		Allow: "OPTIONS, GET, HEAD, PROPFIND, REPORT",
	}).status(200).end();
}

/**
 * Read-only CalDAV endpoint for the timeblocks of a user.
 *
 * URL layout:
 * - `/caldav/` (root, used for discovery)
 * - `/caldav/{userId}/` (principal and calendar home)
 * - `/caldav/{userId}/timeblocks/` (calendar)
 * - `/caldav/{userId}/timeblocks/{syncIdHash}.ics` (calendar object resource, see {@link CalDavService})
 *
 * Calendar apps authenticate with HTTP Basic auth (user name and the token of a CalDAV session).
 */
@Controller()
export class CalDavController {
	@Inject(CalDavService)
	private readonly calDavService: CalDavService;

	@Inject(UserService)
	private readonly userService: UserService;

	constructor(calDavService: CalDavService, userService: UserService) {
		this.calDavService = calDavService;
		this.userService = userService;
	}

	@All(".well-known/caldav")
	wellKnown(@Res() res: Response): void {
		res.redirect(301, CALDAV_PATH);
	}

	@All(["caldav", "caldav/*path"])
	async handle(@Req() req: Request, @Res() res: Response): Promise<void> {
		try {
			await this.dispatch(req, res);
		}
		catch(error) {
			if(error instanceof BadRequestError) {
				res.status(400).type("text/plain").send(error.message);
			}
			else {
				throw error;
			}
		}
	}

	private async dispatch(req: Request, res: Response): Promise<void> {
		if(req.method === "OPTIONS") {
			sendCalDavOptions(res);
			return;
		}

		const login = await this.authenticate(req);
		if(!login) {
			res.status(401).set("WWW-Authenticate", 'Basic realm="TimeSquirrel", charset="UTF-8"').end();
			return;
		}
		const target = this.parsePath(req.path, login.userId);
		if(!target) {
			res.status(404).end();
			return;
		}
		const context: RequestContext = { login };

		switch(req.method) {
			case "PROPFIND":
				await this.propfind(req, res, target, context);
				return;
			case "REPORT":
				await this.report(req, res, target, context);
				return;
			case "GET":
			case "HEAD":
				await this.get(req, res, target, context);
				return;
			default:
				res.status(READ_ONLY_METHODS.includes(req.method) ? 403 : 405).end();
		}
	}

	private async authenticate(req: Request): Promise<CalDavLogin | undefined> {
		const match = /^Basic\s+(\S+)$/i.exec(req.headers.authorization ?? "");
		if(!match) {
			return undefined;
		}
		const credentials = Buffer.from(match[1], "base64").toString("utf8");
		const separator = credentials.indexOf(":");
		if(separator === -1) {
			return undefined;
		}
		return this.userService.checkCalDavLogin(credentials.substring(0, separator), credentials.substring(separator + 1));
	}

	/**
	 * Returns what [path] points to, or undefined if it does not exist (or belongs to another user)
	 */
	private parsePath(path: string, userId: number): Target | undefined {
		let segments: string[];
		try {
			segments = path.split("/").filter(segment => segment).slice(1).map(decodeURIComponent);
		}
		catch {
			return undefined;
		}
		if(segments.length === 0) {
			return { kind: "root" };
		}
		if(segments[0] !== String(userId)) {
			return undefined;
		}
		if(segments.length === 1) {
			return { kind: "principal" };
		}
		if(segments[1] !== CALENDAR_NAME) {
			return undefined;
		}
		if(segments.length === 2) {
			return { kind: "calendar" };
		}
		if(segments.length === 3 && segments[2].endsWith(".ics")) {
			return { kind: "event", syncIdHash: segments[2].slice(0, -4) };
		}
		return undefined;
	}

	private principalHref(userId: number): string {
		return `${CALDAV_PATH}${userId}/`;
	}

	private calendarHref(userId: number): string {
		return `${CALDAV_PATH}${userId}/${CALENDAR_NAME}/`;
	}

	private eventHref(userId: number, syncIdHash: string): string {
		return `${this.calendarHref(userId)}${encodeURIComponent(syncIdHash)}.ics`;
	}

	/**
	 * The sync token never goes below the lastSync of the session, so tokens that were invalidated (see {@link CalDavService.invalidateEntries}) are never handed out again
	 */
	private async getSyncToken(context: RequestContext): Promise<number> {
		context.syncToken ??= Math.max(await this.calDavService.getSyncToken(context.login.userId), context.login.lastSync);
		return context.syncToken;
	}

	private async getProps(target: Target, props: PropName[], context: RequestContext, entry?: CalDavEntryInfo): Promise<PropValues> {
		const userId = context.login.userId;
		const principalHref = `<D:href>${escapeXml(this.principalHref(userId))}</D:href>`;
		const values: PropValues = new Map();
		for(const prop of props) {
			let value: string | null = null;
			if(prop.ns === NS_DAV) {
				switch(prop.name) {
					case "resourcetype":
						value = {
							root: "<D:collection/>",
							principal: "<D:collection/><D:principal/>",
							calendar: "<D:collection/><C:calendar/>",
							event: "",
						}[target.kind];
						break;
					case "displayname":
						value = target.kind === "calendar" || target.kind === "principal" ? "TimeSquirrel" : null;
						break;
					case "current-user-principal":
						value = principalHref;
						break;
					case "principal-URL":
						value = target.kind === "principal" ? principalHref : null;
						break;
					case "owner":
						value = target.kind === "calendar" ? principalHref : null;
						break;
					case "current-user-privilege-set":
						value = "<D:privilege><D:read/></D:privilege><D:privilege><D:read-current-user-privilege-set/></D:privilege>";
						break;
					case "supported-report-set":
						value = target.kind === "calendar"
							? ["<C:calendar-query/>", "<C:calendar-multiget/>", "<D:sync-collection/>"]
								.map(report => `<D:supported-report><D:report>${report}</D:report></D:supported-report>`).join("")
							: null;
						break;
					case "sync-token":
						value = target.kind === "calendar" ? escapeXml(SYNC_TOKEN_PREFIX + await this.getSyncToken(context)) : null;
						break;
					case "getetag":
						value = entry ? escapeXml(`"${entry.syncDate}"`) : null;
						break;
					case "getcontenttype":
						value = entry ? "text/calendar; charset=utf-8; component=vevent" : null;
						break;
				}
			}
			else if(prop.ns === NS_CALDAV) {
				switch(prop.name) {
					case "calendar-home-set":
						value = target.kind === "root" || target.kind === "principal" ? principalHref : null;
						break;
					case "supported-calendar-component-set":
						value = target.kind === "calendar" ? '<C:comp name="VEVENT"/>' : null;
						break;
					case "calendar-data":
						value = entry?.ics != null ? escapeXml(entry.ics) : null;
						break;
				}
			}
			else if(prop.ns === NS_CALENDARSERVER && prop.name === "getctag") {
				value = target.kind === "calendar" ? String(await this.getSyncToken(context)) : null;
			}
			values.set(prop, value);
		}
		return values;
	}

	/**
	 * Returns the requested properties of a PROPFIND or REPORT body. Null means allprop.
	 */
	private getRequestedProps(element: XmlElement | null | undefined): PropName[] | null {
		const prop = findChild(element, NS_DAV, "prop");
		return prop ? prop.children.map(child => ({ ns: child.ns, name: child.name })) : null;
	}

	private async propfind(req: Request, res: Response, target: Target, context: RequestContext): Promise<void> {
		const body = await this.readXml(req);
		if(body && !(body.ns === NS_DAV && body.name === "propfind")) {
			throw new BadRequestError("Expected propfind");
		}
		const requestedProps = this.getRequestedProps(body);
		const props = requestedProps ?? ALLPROP;
		const depth = req.headers.depth === "0" ? 0 : 1;
		const userId = context.login.userId;

		const response = async (href: string, responseTarget: Target, entry?: CalDavEntryInfo) => {
			const values = await this.getProps(responseTarget, props, context, entry);
			if(!requestedProps) {
				// allprop only returns properties that exist
				for(const [prop, value] of values) {
					if(value == null) {
						values.delete(prop);
					}
				}
			}
			return propResponse(href, values);
		};

		const responses: string[] = [];
		switch(target.kind) {
			case "root":
				responses.push(await response(CALDAV_PATH, target));
				if(depth) {
					responses.push(await response(this.principalHref(userId), { kind: "principal" }));
				}
				break;
			case "principal":
				responses.push(await response(this.principalHref(userId), target));
				if(depth) {
					responses.push(await response(this.calendarHref(userId), { kind: "calendar" }));
				}
				break;
			case "calendar":
				await this.calDavService.ensureEntries(userId);
				responses.push(await response(this.calendarHref(userId), target));
				if(depth) {
					for(const entry of await this.calDavService.getEntries(userId, false)) {
						responses.push(await response(this.eventHref(userId, entry.syncIdHash), { kind: "event", syncIdHash: entry.syncIdHash }, entry));
					}
				}
				break;
			case "event": {
				await this.calDavService.ensureEntries(userId);
				const [entry] = await this.calDavService.getEntriesBySyncIdHash(userId, [target.syncIdHash], false);
				if(!entry || entry.deleted) {
					res.status(404).end();
					return;
				}
				responses.push(await response(this.eventHref(userId, entry.syncIdHash), target, entry));
				break;
			}
		}
		this.sendMultistatus(res, multistatus(responses));
	}

	private async report(req: Request, res: Response, target: Target, context: RequestContext): Promise<void> {
		const body = await this.readXml(req);
		if(!body) {
			throw new BadRequestError("Missing report");
		}
		const reportName = `${body.ns}|${body.name}`;
		const supportedReports = [`${NS_CALDAV}|calendar-query`, `${NS_CALDAV}|calendar-multiget`, `${NS_DAV}|sync-collection`];
		if(target.kind !== "calendar" || !supportedReports.includes(reportName)) {
			res.status(403).type("application/xml").send(errorDocument(NS_DAV, "supported-report"));
			return;
		}
		const userId = context.login.userId;
		const props = this.getRequestedProps(body) ?? DEFAULT_REPORT_PROPS;
		const withIcs = props.some(prop => prop.ns === NS_CALDAV && prop.name === "calendar-data");
		await this.calDavService.ensureEntries(userId);

		const entryResponse = async (entry: CalDavEntryInfo) => entry.deleted
			? statusResponse(this.eventHref(userId, entry.syncIdHash), "404 Not Found")
			: propResponse(this.eventHref(userId, entry.syncIdHash), await this.getProps({ kind: "event", syncIdHash: entry.syncIdHash }, props, context, entry));

		const responses: string[] = [];
		switch(body.name) {
			case "calendar-query": {
				const filter = findChild(body, NS_CALDAV, "filter");
				const vcalendarFilter = findChild(filter, NS_CALDAV, "comp-filter");
				const componentFilter = findChild(vcalendarFilter, NS_CALDAV, "comp-filter");
				if(componentFilter && componentFilter.attributes.name?.toUpperCase() !== "VEVENT") {
					break;
				}
				const timeRange = filter && findDescendant(filter, NS_CALDAV, "time-range");
				const range = timeRange && {
					start: this.parseIcalDate(timeRange.attributes.start),
					end: this.parseIcalDate(timeRange.attributes.end),
				};
				for(const entry of await this.calDavService.getEntries(userId, withIcs, range)) {
					responses.push(await entryResponse(entry));
				}
				break;
			}
			case "calendar-multiget": {
				const requested = new Map<string, string>();
				for(const href of body.children.filter(child => child.ns === NS_DAV && child.name === "href")) {
					const hrefTarget = this.parsePath(new URL(href.text, "http://localhost").pathname, userId);
					if(hrefTarget?.kind === "event") {
						requested.set(hrefTarget.syncIdHash, href.text);
					}
					else {
						responses.push(statusResponse(href.text, "404 Not Found"));
					}
				}
				const entries = await this.calDavService.getEntriesBySyncIdHash(userId, [...requested.keys()], withIcs);
				const found = new Map(entries.map(entry => [entry.syncIdHash, entry]));
				for(const [syncIdHash, href] of requested) {
					const entry = found.get(syncIdHash);
					responses.push(entry ? await entryResponse(entry) : statusResponse(href, "404 Not Found"));
				}
				break;
			}
			case "sync-collection": {
				const tokenText = findChild(body, NS_DAV, "sync-token")?.text ?? "";
				let previousToken: number | null = null;
				if(tokenText) {
					previousToken = tokenText.startsWith(SYNC_TOKEN_PREFIX) ? Number(tokenText.substring(SYNC_TOKEN_PREFIX.length)) : NaN;
					// Older tokens might miss tombstones that were already pruned
					if(!Number.isInteger(previousToken) || previousToken < context.login.lastSync) {
						res.status(403).type("application/xml").send(errorDocument(NS_DAV, "valid-sync-token"));
						return;
					}
				}
				// Determine the new token first, so changes that happen in between are reported again next time instead of getting lost
				const syncToken = await this.getSyncToken(context);
				const entries = previousToken == null
					? await this.calDavService.getEntries(userId, withIcs)
					: await this.calDavService.getChangedEntries(userId, previousToken, withIcs);
				for(const entry of entries) {
					responses.push(await entryResponse(entry));
				}
				if(syncToken !== context.login.lastSync) {
					await this.userService.updateSessionLastSync(context.login.sessionId, syncToken);
				}
				this.sendMultistatus(res, multistatus(responses, SYNC_TOKEN_PREFIX + syncToken));
				return;
			}
		}
		this.sendMultistatus(res, multistatus(responses));
	}

	private async get(req: Request, res: Response, target: Target, context: RequestContext): Promise<void> {
		if(target.kind !== "event") {
			res.status(405).set("Allow", "OPTIONS, PROPFIND, REPORT").end();
			return;
		}
		const userId = context.login.userId;
		await this.calDavService.ensureEntries(userId);
		const [entry] = await this.calDavService.getEntriesBySyncIdHash(userId, [target.syncIdHash], true);
		if(!entry || entry.deleted) {
			res.status(404).end();
			return;
		}
		const etag = `"${entry.syncDate}"`;
		res.set("ETag", etag);
		if(req.headers["if-none-match"] === etag) {
			res.status(304).end();
			return;
		}
		res.status(200).type("text/calendar; charset=utf-8").send(entry.ics);
	}

	/**
	 * Parses a UTC date of a time-range filter (e.g. `20260101T000000Z`)
	 */
	private parseIcalDate(value?: string): number | undefined {
		const match = /^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})Z$/.exec(value ?? "");
		if(!match) {
			return undefined;
		}
		const [year, month, day, hour, minute, second] = match.slice(1).map(Number);
		return Date.UTC(year, month - 1, day, hour, minute, second);
	}

	private sendMultistatus(res: Response, xml: string): void {
		res.status(207).type("application/xml; charset=utf-8").send(xml);
	}

	private async readXml(req: Request): Promise<XmlElement | null> {
		const body = await this.readBody(req);
		try {
			return parseXml(body);
		}
		catch {
			throw new BadRequestError("Invalid XML");
		}
	}

	/**
	 * Nest only parses JSON and urlencoded bodies, so the XML body is read from the request stream directly
	 */
	private readBody(req: Request): Promise<string> {
		if(typeof req.body === "string") {
			return Promise.resolve(req.body);
		}
		if(req.readableEnded) {
			return Promise.resolve("");
		}
		return new Promise((resolve, reject) => {
			const chunks: Buffer[] = [];
			let size = 0;
			req.on("data", (chunk: Buffer) => {
				size += chunk.length;
				if(size > MAX_BODY_SIZE) {
					reject(new BadRequestError("Body too large"));
					req.destroy();
					return;
				}
				chunks.push(chunk);
			});
			req.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
			req.on("error", reject);
		});
	}
}
