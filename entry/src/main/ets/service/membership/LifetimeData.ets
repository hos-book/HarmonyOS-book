import { MembershipVerificationError, SubscriptionOrder } from './SubscriptionData';

export class LifetimeEnvelope {
  jwsPurchaseOrder: string = '';
}

export class LifetimeOrder extends SubscriptionOrder {
  price: number = 0;
  currency: string = '';
  signedTime: number = 0;
  purchaseOrderRevocationReasonCode?: string;
  revocationTime?: number;
}

/** 仅接受本应用已验签的非消耗型终身会员订单。 */
export class LifetimePolicy {
  static readonly product: string = 'lastVip';
  static readonly applicationId: string = '6917615941058168740';

  static validate(order: LifetimeOrder, sandbox: boolean, now: number): LifetimeOrder | undefined {
    if (!order || order.applicationId !== LifetimePolicy.applicationId) {
      throw new MembershipVerificationError('Lifetime application ID');
    }
    if (order.environment !== 'NORMAL' && !(sandbox && order.environment === 'SANDBOX')) {
      throw new MembershipVerificationError(order.environment === 'SANDBOX' ?
        'Lifetime sandbox order' : 'Lifetime environment');
    }
    if (order.productId !== LifetimePolicy.product) return undefined;
    if (order.productType !== '1') throw new MembershipVerificationError('Lifetime product type');
    if (typeof order.purchaseToken !== 'string' || !order.purchaseToken ||
      typeof order.purchaseOrderId !== 'string' || !order.purchaseOrderId) {
      throw new MembershipVerificationError('Lifetime order identity');
    }
    if (!Number.isSafeInteger(order.purchaseTime) || order.purchaseTime <= 0 || order.purchaseTime > now + 60000) {
      throw new MembershipVerificationError('Lifetime purchase time');
    }
    if (!Number.isSafeInteger(order.signedTime) || order.signedTime < order.purchaseTime || order.signedTime > now + 60000) {
      throw new MembershipVerificationError('Lifetime signing time');
    }
    if (!Number.isSafeInteger(order.price) || order.price < 0) {
      throw new MembershipVerificationError('Lifetime price');
    }
    if (typeof order.currency !== 'string' || !new RegExp('^[A-Z]{3}$').test(order.currency)) {
      throw new MembershipVerificationError('Lifetime currency');
    }
    if (order.finishStatus !== undefined && !['1', '2'].includes(order.finishStatus)) {
      throw new MembershipVerificationError('Lifetime finish status');
    }
    // "0" 也是撤销原因，不能用数值/真假转换漏掉退款订单。
    if (order.purchaseOrderRevocationReasonCode !== undefined || order.revocationTime !== undefined) return undefined;
    return order;
  }
}
