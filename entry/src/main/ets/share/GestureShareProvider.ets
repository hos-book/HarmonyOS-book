import { systemShare } from '@kit.ShareKit';

export interface GestureShareProvider {
  canShare(): boolean;
  getFileShareData(): systemShare.SharedData | undefined;
}
