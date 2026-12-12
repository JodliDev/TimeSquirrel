import { vi } from "vitest";

/**
 * The server reads the environment once when src/environment.ts is imported. The e2e tests change it per test (with
 * vi.stubEnv), so every export is replaced by a getter that reads the current environment on each access.
 */
vi.mock("../src/environment", async (importOriginal) => {
	const actual = await importOriginal<typeof import("../src/environment")>();
	const live: Record<string, unknown> = { readEnvironment: actual.readEnvironment };
	for(const key of Object.keys(actual.readEnvironment())) {
		Object.defineProperty(live, key, {
			enumerable: true,
			get: () => actual.readEnvironment()[key as keyof ReturnType<typeof actual.readEnvironment>],
		});
	}
	return live;
});
