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
import { SessionStatus, UserService } from "../services/user.service";

export const Payment = Reflector.createDecorator<boolean>();

export function responseMessage(message: string) {
	return { success: false, message: message };
}

@Injectable()
export class SessionGuard implements CanActivate {
	@Inject(UserService)
	private readonly userService: UserService;
	
	@Inject(Reflector)
	private readonly reflector: Reflector;

	constructor(userService: UserService, reflector: Reflector) {
		this.userService = userService;
		this.reflector = reflector;
	}

	async canActivate(context: ExecutionContext): Promise<boolean> {
		const request = context.switchToHttp().getRequest();
		const requirePayment = this.reflector.get(Payment, context.getHandler());
		const { userId, token, clientVersion } = request.body ?? {};

		const { status, teamId, permissions, purchaseIdVersion } = await this.userService.checkSession(userId, token, false, clientVersion);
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
