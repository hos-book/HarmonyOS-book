import lazy { harmonyShare } from '@kit.ShareKit';
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { GestureShareProvider } from './GestureShareProvider';

/** Register one provider for the visible window and answer the system share request. */
export class GestureShareManager {
  private static instance: GestureShareManager = new GestureShareManager();
  private provider: GestureShareProvider | undefined = undefined;
  private windowId: number | undefined = undefined;

  static getInstance(): GestureShareManager { return GestureShareManager.instance; }

  enable(context: common.Context, provider: GestureShareProvider): void {
    if (!canIUse('SystemCapability.Collaboration.HarmonyShare')) return;
    this.disable();
    this.provider = provider;
    window.getLastWindow(context).then((win: window.Window): void => {
      if (this.provider !== provider) return;
      const id = win.getWindowProperties().id;
      harmonyShare.on('gesturesShare', { windowId: id }, (target: harmonyShare.SharableTarget): void => {
        try {
          const data = this.provider?.canShare() ? this.provider.getFileShareData() : undefined;
          const result = data ? target.share(data) : target.reject(harmonyShare.SharableErrorCode.NO_CONTENT_ERROR);
          result.catch((): void => { console.warn('[GestureShare] transfer failed'); });
        } catch (_error) {
          target.reject(harmonyShare.SharableErrorCode.NO_CONTENT_ERROR)
            .catch((): void => { console.warn('[GestureShare] response failed'); });
        }
      });
      this.windowId = id;
    }).catch((): void => { console.warn('[GestureShare] registration failed'); });
  }

  disable(owner?: GestureShareProvider): void {
    if (owner && owner !== this.provider) return;
    this.provider = undefined;
    if (this.windowId === undefined) return;
    try { harmonyShare.off('gesturesShare', { windowId: this.windowId }); }
    catch (_error) { console.warn('[GestureShare] release failed'); }
    this.windowId = undefined;
  }
}
