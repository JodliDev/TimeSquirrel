/**
 * Type declarations for the parts of nearest-color that are used here
 */
declare module "nearest-color" {
	interface RGB {
		r: number;
		g: number;
		b: number;
	}

	interface ColorMatch {
		name: string;
		value: string;
		rgb: RGB;
		distance: number;
	}

	const nearestColor: {
		from(colors: Record<string, string | RGB>): (color: string | RGB) => ColorMatch;
	};
	export default nearestColor;
}
