import { describe, expect, it } from "vitest";
import { argbToHex, hexToArgb } from "../../src/caldav/calendar-changes";

describe("hexToArgb", () => {
	it("converts colors with and without alpha", () => {
		expect(hexToArgb("#336699")).toBe(0xFF336699);
		expect(hexToArgb("#33669980")).toBe(0x80336699);
		expect(hexToArgb("ff0000")).toBe(0xFFFF0000);
	});

	it("rejects invalid colors", () => {
		expect(hexToArgb("")).toBeUndefined();
		expect(hexToArgb("#12345")).toBeUndefined();
		expect(hexToArgb("red")).toBeUndefined();
	});

	it("is the opposite of argbToHex", () => {
		expect(argbToHex(hexToArgb("#E8742B"))).toBe("#E8742B");
	});
});
