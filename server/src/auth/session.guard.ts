import {
	CanActivate,
	ExecutionContext,
	Inject,
	Injectable,
	UnauthorizedException,
} from "@nestjs/common";
import { UserService } from "../user.service";

@Injectable()
export class SessionGuard implements CanActivate {
	@Inject(UserService)
	private readonly userService: UserService;

	constructor(userService: UserService) {
		this.userService = userService;
	}

	responseMessage(message: string) {
		return { success: false, message: message };
	}
	async canActivate(context: ExecutionContext): Promise<boolean> {
		const request = context.switchToHttp().getRequest();
		const { userId, token } = request.body ?? {};

		const isValid = await this.userService.checkSession(userId, token);
		if (!isValid) {
			throw new UnauthorizedException(this.responseMessage("errorNoPermission"));
		}

		request.user = { userId, token };
		return true;
	}
}
