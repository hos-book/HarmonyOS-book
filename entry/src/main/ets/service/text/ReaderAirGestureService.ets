import { UIContext } from '@kit.ArkUI';
import lazy { SmartGestureController, BaseGestureHandlingProposal, GestureHandlingResolution,
  NoneActionProposal } from '@kit.ArkUI';
import { PlatformCompat } from '../../utils/PlatformCompat';

/** Map system page and scroll intentions to the reader's existing navigation. */
export class ReaderAirGestureService {
  private controller: SmartGestureController | null = null;
  private turn: (() => boolean) | null = null;
  private monitor = (proposal: BaseGestureHandlingProposal): GestureHandlingResolution => {
    const navigation = proposal.action === SmartGestureAction.PAGE_FORWARD ||
      proposal.action === SmartGestureAction.SCROLL_FORWARD || proposal.operateIntention === OperateIntention.SLIDE_FORWARD;
    const consumed = navigation && (this.turn?.() ?? false);
    const resolution = new GestureHandlingResolution(consumed);
    if (consumed) resolution.selectedProposal = new NoneActionProposal();
    return resolution;
  };

  setEnabled(context: UIContext, enabled: boolean, turn: () => boolean): void {
    if (!PlatformCompat.supports(26)) return;
    this.turn = turn;
    if (enabled && this.controller === null) {
      this.controller = context.getSmartGestureController();
      this.controller.registerMonitor(this.monitor);
    } else if (!enabled) this.dispose();
  }

  dispose(): void {
    this.controller?.unregisterMonitor(this.monitor);
    this.controller = null;
    this.turn = null;
  }
}
