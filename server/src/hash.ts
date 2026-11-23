import { createHash } from "crypto";

/** SHA-256 hash (hex) of a secret, so that the secret itself does not need to be stored */
export function hashSecret(secret: string): string {
	return createHash("sha256").update(secret).digest("hex");
}
