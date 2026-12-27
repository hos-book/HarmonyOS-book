import { connection } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';

/** 朗读合成等待网络恢复：切网或前后台切换期间旧连接会失效，重试前先确认默认网络可用。 */
export class SpeechNetworkGate {
  private static readonly instance: SpeechNetworkGate = new SpeechNetworkGate();
  private observer: connection.NetConnection | null = null;
  private listeners: Set<() => void> = new Set<() => void>();

  static getInstance(): SpeechNetworkGate { return SpeechNetworkGate.instance; }

  /** 默认网络是否可用；查询失败按不可用处理，交给重试等待恢复。 */
  isOnline(): boolean {
    try {
      return connection.getDefaultNetSync().netId > 0;
    } catch (_error) { return false; }
  }

  /** 网络恢复可用时通知，返回取消订阅函数。 */
  whenAvailable(listener: () => void): () => void {
    this.listeners.add(listener);
    this.observe();
    return (): void => { this.listeners.delete(listener); };
  }

  private observe(): void {
    if (this.observer !== null) return;
    try {
      const observer = connection.createNetConnection();
      this.observer = observer;
      observer.on('netAvailable', (_network: connection.NetHandle): void => { this.notify(); });
      observer.on('netCapabilitiesChange', (_info: connection.NetCapabilityInfo): void => {
        if (this.isOnline()) this.notify();
      });
      observer.register((error: BusinessError): void => {
        if (!error) return;
        if (this.observer === observer) this.observer = null;
      });
    } catch (_error) { this.observer = null; }
  }

  private notify(): void {
    const pending: (() => void)[] = Array.from(this.listeners);
    for (const listener of pending) listener();
  }
}