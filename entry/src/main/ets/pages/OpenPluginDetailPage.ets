import { OpenPack, OpenPluginService, PluginInput, PluginRoute, capabilityTitle } from '../service/OpenPluginService';
import { ReadingLoginCard } from '../components/ReadingLoginCard';
import { FrostedPageHeader } from '../components/FrostedPageHeader';
import { ModelGroup } from '../components/ModelManagementRow';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { AppColor, AppFont, AppRadius, AppSpace, AppTheme } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';
import { QingyePanel, QingyePanelRoute } from '../model/QingyePlugin';
import { QingyeSettings } from '../components/QingyeSettings';

@ComponentV2
export struct OpenPluginDetailPage {
  @Require @Param navStack: NavPathStack;
  @Require @Param pluginId: string;
  @Local service: OpenPluginService = OpenPluginService.instance;
  @Local headerHeight: number = WindowUtils.getStatusBarHeightVp() + 56;

  @Computed
  get pack(): OpenPack | undefined {
    return this.service.packs.find((item: OpenPack): boolean => item.id === this.pluginId);
  }

  private open(capability: string, action: string): void {
    const input = new PluginInput();
    input.capability = capability;
    input.action = action;
    this.navStack.pushPathByName('openPlugin', new PluginRoute(this.pluginId, input));
  }

  private openQingye(panel: QingyePanel): void {
    const route = new QingyePanelRoute();
    route.id = this.pluginId; route.panel = panel.path; route.title = panel.title; route.handler = panel.handler;
    route.input = JSON.stringify({ tabId: panel.id, source: 'tools' });
    this.navStack.pushPathByName('qingyePanel', route);
  }

  private async remove(): Promise<void> {
    try {
      await this.service.remove(this.pluginId);
      this.navStack.pop();
    } catch (_error) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.comic_plugin_operation_error') });
    }
  }

  @Builder
  private link(label: Resource, capability: string, action: string): void {
    Row() {
      Text(label).fontSize(AppFont.BodyL).fontColor(AppTheme.TextPrimary).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(20).fontColor([AppTheme.TextTertiary]).width(28)
    }.width('100%').constraintSize({ minHeight: 48 }).padding({ left: AppSpace.Md, right: AppSpace.Xs })
      .enabled(this.pack?.active === true).opacity(this.pack?.active ? 1 : 0.4)
      .onClick((): void => this.open(capability, action))
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Scroll() {
        Column() {
          if (this.pack) {
            if (this.pluginId === 'io.yg.weread' && !this.pack.qy) {
              ModelGroup({ title: $r('app.string.jtp_account') }) {
                ReadingLoginCard()
              }
            }
            ModelGroup({ title: $r('app.string.jtp_features') }) {
              if (this.pack.qy) {
                ForEach(this.pack.qy.panels, (panel: QingyePanel) => {
                  Row() {
                    Text(panel.title).fontSize(AppFont.BodyL).fontColor(AppTheme.TextPrimary).layoutWeight(1)
                    SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(20).fontColor([AppTheme.TextTertiary]).width(28)
                  }.width('100%').constraintSize({ minHeight: 48 }).padding({ left: AppSpace.Md, right: AppSpace.Xs })
                    .enabled(this.pack?.active === true).onClick((): void => this.openQingye(panel))
                }, (panel: QingyePanel): string => panel.kind + ':' + panel.id)
              } else {
              if (this.pluginId === 'io.yg.weread') {
                this.link($r('app.string.jt_discover'), 'chapterComment', 'discover')
              }
              ForEach(this.pack.capabilities, (key: string) => {
                this.link(capabilityTitle(key), key, 'home')
              }, (key: string): string => key)
              if (this.pack.commentHosts?.length && this.pack.capabilities.includes('chapterComment')) {
                this.link($r('app.string.jt_settings'), 'chapterComment', 'settings')
              }
              }
            }
            if (this.pack.qy && ((this.pack.qy.settings?.length ?? 0) > 0 || (this.pack.qy.actions?.length ?? 0) > 0)) {
              QingyeSettings({ pack: this.pack, navStack: this.navStack })
            }
            Button($r('app.string.jtp_remove'), { type: ButtonType.Normal })
              .width('100%').height(48).fontSize(AppFont.BodyL).fontColor($r('sys.color.ohos_id_color_warning'))
              .borderRadius(AppRadius.Lg).backgroundColor(SecondaryPageTheme.surface()).margin({ top: AppSpace.Md })
              .onClick((): void => {
                this.getUIContext().showAlertDialog({ title: $r('app.string.jtp_remove'), message: this.pack?.name ?? '',
                  primaryButton: { value: $r('app.string.common_cancel'), action: (): void => {} },
                  secondaryButton: { value: $r('app.string.common_delete'), action: (): void => { this.remove(); } } });
              })
          }
        }.width('100%').constraintSize({ maxWidth: 760 })
          .padding({ left: AppSpace.Md, right: AppSpace.Md, top: this.headerHeight + AppSpace.Xs,
            bottom: WindowUtils.getBottomSafeVp() + AppSpace.Md })
      }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
      FrostedPageHeader({ onHeightChange: (height: number): void => { this.headerHeight = height; } }) {
        Row({ space: AppSpace.Sm }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).fontColor([AppTheme.TextPrimary])
          }.width(40).height(40).backgroundColor(Color.Transparent)
            .accessibilityText($r('app.string.common_back')).onClick((): void => { this.navStack.pop(); })
          Text(this.pack?.name ?? '').fontSize(AppFont.Title).fontWeight(FontWeight.Bold).fontColor(AppTheme.TextPrimary)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.width('100%').padding({ left: AppSpace.Sm, right: AppSpace.Md,
          top: WindowUtils.getStatusBarHeightVp() + AppSpace.Sm, bottom: AppSpace.Sm })
      }
    }.width('100%').height('100%').backgroundColor(SecondaryPageTheme.background(AppTheme.SettingsBackground))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
