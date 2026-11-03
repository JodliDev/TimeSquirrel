import { defineConfig } from "vitest/config";

export default defineConfig({
	test: {
		environment: "node",
		coverage: {
			include: ["src/**/*.ts"],
			reportsDirectory: "coverage",
		},
		projects: [
			{
				extends: true,
				test: {
					name: "unit",
					include: ["src/**/*.spec.ts"],
				},
			},
			{
				extends: true,
				test: {
					name: "e2e",
					include: ["test/**/*.e2e-spec.ts"],
					// All test files use the same SQLite database, parallel writes from several processes fail with "database is locked"
					fileParallelism: false,
				},
			},
		],
	},
});
