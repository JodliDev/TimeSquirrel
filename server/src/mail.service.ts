import { Injectable, Logger } from "@nestjs/common";
import { createTransport, Transporter } from "nodemailer";

/**
 * Sends emails via SMTP. Configured via the environment variables
 * SMTP_HOST, SMTP_PORT (default 587, implicit TLS for 465), SMTP_USER, SMTP_PASSWORD and SMTP_FROM (defaults to SMTP_USER).
 * Without SMTP_HOST, no emails are sent.
 */
@Injectable()
export class MailService {
	private readonly logger = new Logger(MailService.name);
	private readonly transporter?: Transporter;
	private readonly from?: string;
	
	constructor() {
		const host = process.env.SMTP_HOST;
		if(!host) {
			return;
		}
		const port = Number(process.env.SMTP_PORT) || 587;
		const user = process.env.SMTP_USER;
		this.transporter = createTransport({
			host,
			port,
			secure: port === 465,
			auth: user ? { user, pass: process.env.SMTP_PASSWORD } : undefined,
		});
		this.from = process.env.SMTP_FROM || user;
	}
	
	get isConfigured(): boolean {
		return !!this.transporter;
	}
	
	/** Sends an email to [to]. Does nothing (except logging a warning) if SMTP is not configured. */
	async send(to: string, subject: string, text: string): Promise<void> {
		if(!this.transporter) {
			this.logger.warn(`SMTP is not configured. Email "${subject}" was not sent.`);
			this.logger.log(`Subject: ${subject}\n${text}`);
			return;
		}
		await this.transporter.sendMail({ from: this.from, to, subject, text });
	}
}
