import {
	CanActivate,
	ExecutionContext,
	HttpException,
	HttpStatus,
	Inject,
	Injectable,
	UnauthorizedException,
} from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import { SessionService, SessionStatus } from "../services/session.service";

export const Payment = Reflector.createDecorator<boolean>();

@Injectable()
export class SessionGuard implements CanActivate {
	@Inject(SessionService)
	private readonly sessionService: SessionService;
	
	@Inject(Reflector)
	private readonly reflector: Reflector;

	constructor(sessionService: SessionService, reflector: Reflector) {
		this.sessionService = sessionService;
		this.reflector = reflector;
	}

	async canActivate(context: ExecutionContext): Promise<boolean> {
		const request = context.switchToHttp().getRequest();
		const requirePayment = this.reflector.get(Payment, context.getHandler());
		const { userId, token, clientVersion } = request.body ?? {};

		const { status, teamId, permissions, purchaseIdVersion } = await this.sessionService.checkSession(userId, token, false, clientVersion);
		if(status == SessionStatus.Invalid) {
			throw new UnauthorizedException({ success: false, message: "errorNoPermission" });
		}
		else if(requirePayment && status == SessionStatus.PaymentExpired) {
			throw new HttpException(
				{ success: false, message: "errorPaymentExpired", data: { teamId: teamId, permissions: permissions } },
				HttpStatus.PAYMENT_REQUIRED
			);
		}
		else {
			request.user = { userId, token, status, teamId, permissions, purchaseIdVersion };
			return true;
		}
	}
}
