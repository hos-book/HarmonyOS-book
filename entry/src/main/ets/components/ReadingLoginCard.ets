import { ReadingAccount } from '../service/ReadingAccount';
import { AppColor, AppTheme } from '../theme/Theme';
import { InfinityLoadingIndicator } from './InfinityLoadingIndicator';

@ComponentV2
export struct ReadingLoginCard {
  @Local signedIn: boolean = false;
  @Local scanning: boolean = false;
  @Local uid: string = '';
  @Local otp: string = '';
  @Local needsCode: boolean = false;
  @Local expired: boolean = false;
  @Local failed: boolean = false;
  private session: ReadingAccount | null = null;

  aboutToAppear(): void {
    ReadingAccount.cookie().then((cookie: string): void => { this.signedIn = cookie.includes('wr_skey='); });
  }

  aboutToDisappear(): void { this.session = null; }

  private async scan(begin: boolean): Promise<void> {
    if (begin) {
      this.session = new ReadingAccount();
      this.uid = '';
      this.otp = '';
    }
    const session = this.session;
    if (!session) return;
    this.scanning = true;
    this.expired = false;
    this.failed = false;
    this.needsCode = false;
    try {
      if (begin) {
        const start = await session.begin();
        if (session !== this.session) return;
        if (!start.uid) throw new Error('login_uid');
        this.uid = start.uid;
      }
      while (this.session === session) {
        const result = await session.poll(this.uid, this.otp);
        if (session !== this.session) return;
        if (result.cookie) {
          await ReadingAccount.save(result.cookie);
          this.signedIn = true;
          this.scanning = false;
          return;
        }
        if (result.status === 'LOGIN_TIMEOUT' || result.status === 'LOGIN_DECLINED') {
          this.expired = true;
          return;
        }
        if (['NEED_OTP', 'OTP_NOT_MATCH', 'OTP_EXPIRED'].includes(result.status ?? '')) {
          this.needsCode = true;
          return;
        }
        await new Promise<void>((resolve): void => { setTimeout(resolve, 1500); });
      }
    } catch (_error) {
      if (session === this.session) this.failed = true;
    }
  }

  build() {
    Column({ space: 8 }) {
      Row() {
        Text(this.signedIn ? $r('app.string.jt_online') : $r('app.string.jt_offline'))
          .fontColor(AppTheme.TextPrimary).layoutWeight(1)
        if (this.signedIn) {
          Button($r('app.string.jt_logout')).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
            .onClick(async (): Promise<void> => {
              this.session = null;
              await ReadingAccount.logout();
              this.signedIn = false;
            })
        } else {
          Button(this.scanning ? $r('app.string.jt_renew') : $r('app.string.jt_scan'))
            .backgroundColor(AppColor.Brand).onClick((): void => { this.scan(true); })
        }
      }.width('100%')
      if (this.scanning) {
        if (this.failed || this.expired) {
          Text(this.expired ? $r('app.string.jt_expired') : $r('app.string.comic_plugin_operation_error'))
            .fontColor(AppTheme.TextSecondary)
        } else if (this.needsCode) {
          TextInput({ text: this.otp, placeholder: $r('app.string.jt_code') })
            .onChange((value: string): void => { this.otp = value; })
            .onSubmit((): void => { this.scan(false); })
        } else if (this.uid) {
          QRCode('https://weread.qq.com/web/confirm?uid=' + encodeURIComponent(this.uid))
            .width(168).height(168).color(Color.Black).backgroundColor(Color.White)
          Text($r('app.string.jt_confirm')).fontSize(13).fontColor(AppTheme.TextSecondary)
        } else {
          InfinityLoadingIndicator({ indicatorSize: 24 })
        }
        Button($r('app.string.common_close')).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
          .onClick((): void => { this.session = null; this.scanning = false; })
      }
    }.width('100%').padding(10)
  }
}
