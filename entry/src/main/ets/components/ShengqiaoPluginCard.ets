import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { ShengqiaoState } from '../model/ShengqiaoPlugin';
import { ShengqiaoPluginService } from '../service/text/ShengqiaoPluginService';
import { ShengqiaoSynthesis, ShengqiaoTtsService } from '../service/text/ShengqiaoTtsService';
import { InfinityLoadingIndicator } from './InfinityLoadingIndicator';
import { AppColor, AppFont, AppRadius, AppSpace, AppTheme } from '../theme/Theme';

@ComponentV2
export struct ShengqiaoPluginCard {
  @Param blocked: boolean = false;
  @Event onNavigate: (route: string) => void = () => {};
  @Local state: ShengqiaoState = ShengqiaoPluginService.instance.state;
  private plugin: ShengqiaoPluginService = ShengqiaoPluginService.instance;
  private testRequest: ShengqiaoSynthesis | null = null;

  aboutToDisappear(): void { this.testRequest?.cancel(); }

  private async test(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    const voice = this.plugin.voices().find((item): boolean => this.plugin.voice(item.modelId)?.channel === 'edge');
    if (!context || !voice || this.state.testing) return;
    this.state.testing = true;
    this.state.result = $r('app.string.shengqiao_testing');
    this.testRequest = new ShengqiaoSynthesis();
    try { await this.testRequest.synthesize(voice, context.resourceManager.getStringSync($r('app.string.shengqiao_sample').id)); }
    catch (error) { this.state.result = ShengqiaoTtsService.errorMessage(error); }
    finally { this.testRequest = null; this.state.testing = false; }
  }

  build() {
    Column() {
      Divider().strokeWidth(0.5).color(AppTheme.Divider)
      Button({ type: ButtonType.Normal }) {
        Row({ space: AppSpace.Sm }) {
          Text($r('app.string.shengqiao_account')).fontSize(AppFont.Body).fontColor(AppTheme.TextPrimary).layoutWeight(1)
          Text(this.state.loggedIn ? $r('app.string.shengqiao_account_ready') : $r('app.string.shengqiao_account_pending'))
            .fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.TextTertiary])
        }.width('100%')
      }.width('100%').height(44).padding(0).backgroundColor(Color.Transparent).borderRadius(AppRadius.Sm)
        .enabled(!this.blocked && !this.state.busy && !this.state.testing)
        .onClick((): void => { this.onNavigate('shengqiaoAccount'); })
      Button({ type: ButtonType.Normal }) {
        Row({ space: AppSpace.Sm }) {
          Text($r('app.string.tts_voice_management')).fontSize(AppFont.Body).fontColor(AppTheme.TextPrimary).layoutWeight(1)
          Text($r('app.string.shengqiao_voice_count', this.state.voiceCount)).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.TextTertiary])
        }.width('100%')
      }.width('100%').height(44).padding(0).backgroundColor(Color.Transparent).borderRadius(AppRadius.Sm)
        .enabled(this.state.active && !this.blocked && !this.state.busy && !this.state.testing)
        .onClick((): void => { this.onNavigate('voiceManagement'); })
      Button({ type: ButtonType.Normal }) {
        Row({ space: AppSpace.Sm }) {
          Text($r('app.string.shengqiao_voice_debug')).fontSize(AppFont.Body).fontColor(AppTheme.TextPrimary).layoutWeight(1)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.TextTertiary])
        }.width('100%')
      }.width('100%').height(44).padding(0).backgroundColor(Color.Transparent).borderRadius(AppRadius.Sm)
        .enabled(this.state.active && !this.blocked && !this.state.busy && !this.state.testing)
        .onClick((): void => { this.onNavigate('shengqiaoDebug'); })
      Divider().strokeWidth(0.5).color(AppTheme.Divider).margin({ top: AppSpace.Xs })
      Row({ space: AppSpace.Sm }) {
        if (this.state.testing || this.state.busy) { InfinityLoadingIndicator({ indicatorSize: 16 }) }
        Column({ space: AppSpace.Xs }) {
          Text($r('app.string.shengqiao_recent_result')).fontSize(AppFont.Caption).fontColor(AppTheme.TextTertiary)
          Text(this.state.result || $r('app.string.shengqiao_result_pending')).fontSize(AppFont.Caption)
            .fontColor(AppTheme.TextSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button($r('app.string.shengqiao_test'), { type: ButtonType.Normal }).height(36)
          .fontSize(AppFont.Caption).fontColor(AppColor.Brand).backgroundColor(SecondaryPageTheme.surface(AppTheme.SettingsBackground))
          .borderRadius(AppRadius.Sm).padding({ left: AppSpace.Md, right: AppSpace.Md })
          .enabled(this.state.active && !this.blocked && !this.state.busy && !this.state.testing)
          .onClick((): void => { this.test(); })
      }.width('100%').padding({ top: AppSpace.Xs, bottom: AppSpace.Xs })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
