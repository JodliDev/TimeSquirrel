import { createHash } from "crypto";

/** SHA-256 hash (hex) of a secret, so that the secret itself does not need to be stored */
export function hashSecret(secret: string): string {
	return createHash("sha256").update(secret).digest("hex");
}


/**
 * Token of a user that is sent to the client (as part of its app user id, see PaymentService.getCloudAppUserId).
 * Derived from User.userPassword, which never leaves the server.
 */
export function getUserToken(userPassword: string): string {
	return hashSecret(userPassword);
}

/**
 * Token of a team that is sent to the client (as part of its app user id, see PaymentService.getTeamAppUserId).
 * Derived from Teams.teamPassword, which never leaves the server.
 */
export function getTeamToken(teamPassword: string): string {
	return hashSecret(teamPassword);
}
