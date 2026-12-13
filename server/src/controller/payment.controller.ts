import { Body, Controller, Inject, Post, UseGuards } from "@nestjs/common";
import { PaymentService } from "../services/payment.service";
import { SessionGuard } from "../auth/session.guard";
import { CurrentScope, CurrentUserId } from "../auth/user.decorator";
import { UserScope } from "../auth/scope";
import { DomainTransferService, TransferDomainRequest } from "../services/domain-transfer.service";
import { IpLimit } from "../auth/ip-throttler.guard";

/** Payments of the cloud sync. Accessible without payment, so that locked users can unlock the sync */
@Controller()
export class PaymentController {
	@Inject(PaymentService)
	private readonly paymentService: PaymentService;

	@Inject(DomainTransferService)
	private readonly domainTransferService: DomainTransferService;

	constructor(paymentService: PaymentService, domainTransferService: DomainTransferService) {
		this.paymentService = paymentService;
		this.domainTransferService = domainTransferService;
	}

	/** Called after a subscription of the cloud sync was bought or restored in [shop] */
	@UseGuards(SessionGuard)
	@Post("api/payment/confirmCloudPayment")
	async cloudSync(
		@CurrentUserId() userId: number,
		@Body("shop") shop?: string,
	) {
		return this.paymentService.confirmCloudPayment(userId, shop);
	}

	/** Moves the purchases of a self hosted server from [oldDomain] to [newDomain] (via the cloud server) */
	@UseGuards(SessionGuard)
	@Post("api/payment/transferDomain")
	async transferDomain(
		@CurrentScope() scope: UserScope,
		@Body("oldDomain") oldDomain?: unknown,
		@Body("newDomain") newDomain?: unknown,
	) {
		return this.domainTransferService.transferDomain(scope, oldDomain, newDomain);
	}

	/**
	 * Called by self-hosted servers (see transferDomain). Authorized by the passwords of the account and team.
	 * Limited per IP, so a single IP can not use up the total limit of DomainTransferService
	 */
	@IpLimit(10, 60 * 60 * 1000)
	@Post("api/payment/transferDomainForSelfHosted")
	async transferDomainForSelfHosted(@Body() request: TransferDomainRequest) {
		return this.domainTransferService.transferForSelfHosted(request ?? {});
	}
}
