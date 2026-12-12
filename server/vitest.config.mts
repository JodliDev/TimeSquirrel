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
					include: ["test/**/*.spec.ts"],
				},
			},
			{
				extends: true,
				test: {
					name: "e2e",
					include: ["test/**/*.e2e-spec.ts"],
					setupFiles: ["test/environment.setup.ts"],
				},
			},
		],
	},
});
