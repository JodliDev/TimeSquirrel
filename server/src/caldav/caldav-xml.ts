import { XMLParser } from "fast-xml-parser";

export const NS_DAV = "DAV:";
export const NS_CALDAV = "urn:ietf:params:xml:ns:caldav";
export const NS_CALENDARSERVER = "http://calendarserver.org/ns/";
export const NS_APPLE = "http://apple.com/ns/ical/";

const PREFIXES: Record<string, string> = {
	[NS_DAV]: "D",
	[NS_CALDAV]: "C",
	[NS_CALENDARSERVER]: "CS",
	[NS_APPLE]: "A",
};

/**
 * An XML element with its namespace resolved
 */
export interface XmlElement {
	ns: string;
	name: string;
	attributes: Record<string, string>;
	children: XmlElement[];
	text: string;
}

export interface PropName {
	ns: string;
	name: string;
}

/**
 * A property of a multistatus response: the inner XML of the property element, or null if the property does not exist
 */
export type PropValues = Map<PropName, string | null>;

const parser = new XMLParser({
	preserveOrder: true,
	ignoreAttributes: false,
	attributeNamePrefix: "",
	parseTagValue: false,
	parseAttributeValue: false,
	trimValues: true,
});

/**
 * Parses [xml] into a tree of {@link XmlElement}s. Returns null for an empty body.
 * Throws if [xml] is not well-formed.
 */
export function parseXml(xml: string): XmlElement | null {
	if(!xml.trim()) {
		return null;
	}
	const nodes = parser.parse(xml) as any[];
	const root = convertNodes(nodes, {}).find(node => node);
	if(!root) {
		throw new Error("No root element");
	}
	return root;
}

function convertNodes(nodes: any[], namespaces: Record<string, string>): XmlElement[] {
	const result: XmlElement[] = [];
	for(const node of nodes) {
		const tagName = Object.keys(node).find(key => key !== ":@");
		if(!tagName || tagName === "#text" || tagName.startsWith("?")) {
			continue;
		}
		const attributes: Record<string, string> = node[":@"] ?? {};
		const scopedNamespaces = { ...namespaces };
		for(const [key, value] of Object.entries(attributes)) {
			if(key === "xmlns") {
				scopedNamespaces[""] = value;
			}
			else if(key.startsWith("xmlns:")) {
				scopedNamespaces[key.substring(6)] = value;
			}
		}
		const separator = tagName.indexOf(":");
		const prefix = separator === -1 ? "" : tagName.substring(0, separator);
		const childNodes: any[] = node[tagName] ?? [];
		result.push({
			ns: scopedNamespaces[prefix] ?? "",
			name: separator === -1 ? tagName : tagName.substring(separator + 1),
			attributes,
			children: convertNodes(childNodes, scopedNamespaces),
			text: childNodes.filter(child => "#text" in child).map(child => String(child["#text"])).join(""),
		});
	}
	return result;
}

export function findChild(element: XmlElement | null | undefined, ns: string, name: string): XmlElement | undefined {
	return element?.children.find(child => child.ns === ns && child.name === name);
}

/**
 * Finds the first descendant (depth first) of [element] with the given name
 */
export function findDescendant(element: XmlElement, ns: string, name: string): XmlElement | undefined {
	for(const child of element.children) {
		if(child.ns === ns && child.name === name) {
			return child;
		}
		const found = findDescendant(child, ns, name);
		if(found) {
			return found;
		}
	}
	return undefined;
}

export function escapeXml(text: string): string {
	return text
		.replace(/&/g, "&amp;")
		.replace(/</g, "&lt;")
		.replace(/>/g, "&gt;")
		.replace(/"/g, "&quot;");
}

/**
 * Creates a multistatus document from a list of response elements
 */
export function multistatus(responses: string[], syncToken?: string): string {
	const namespaces = Object.entries(PREFIXES).map(([ns, prefix]) => `xmlns:${prefix}="${ns}"`).join(" ");
	return `<?xml version="1.0" encoding="utf-8"?>\n<D:multistatus ${namespaces}>`
		+ responses.join("")
		+ (syncToken != null ? `<D:sync-token>${escapeXml(syncToken)}</D:sync-token>` : "")
		+ "</D:multistatus>";
}

export function propResponse(href: string, props: PropValues): string {
	const found: string[] = [];
	const missing: string[] = [];
	for(const [prop, value] of props) {
		if(value == null) {
			missing.push(propElement(prop, ""));
		}
		else {
			found.push(propElement(prop, value));
		}
	}
	const propstat = (elements: string[], status: string) =>
		elements.length ? `<D:propstat><D:prop>${elements.join("")}</D:prop><D:status>HTTP/1.1 ${status}</D:status></D:propstat>` : "";
	return `<D:response><D:href>${escapeXml(href)}</D:href>`
		+ propstat(found, "200 OK")
		+ propstat(missing, "404 Not Found")
		+ "</D:response>";
}

export function statusResponse(href: string, status: string): string {
	return `<D:response><D:href>${escapeXml(href)}</D:href><D:status>HTTP/1.1 ${status}</D:status></D:response>`;
}

export function errorDocument(ns: string, condition: string): string {
	return `<?xml version="1.0" encoding="utf-8"?>\n<D:error xmlns:D="${NS_DAV}">${propElement({ ns, name: condition }, "")}</D:error>`;
}

function propElement(prop: PropName, content: string): string {
	const prefix = PREFIXES[prop.ns];
	const tag = prefix ? `${prefix}:${prop.name}` : prop.ns ? `X:${prop.name}` : prop.name;
	const namespace = prefix ? "" : prop.ns ? ` xmlns:X="${escapeXml(prop.ns)}"` : ` xmlns=""`;
	return content ? `<${tag}${namespace}>${content}</${tag}>` : `<${tag}${namespace}/>`;
}
