/**
 * Error with an HTTP status that is sent to the CalDAV client
 */
export class CalDavError extends Error {
	readonly expose = true;
	readonly status: number;

	constructor(status: number, message: string) {
		super(message);
		this.status = status;
	}
}
