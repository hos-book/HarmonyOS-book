import { QyPanel } from '../service/QyPluginService';
import { QyPanelRoute } from './QyPanelPage';
import { OpenPack, OpenPluginService, PluginInput, PluginRoute, capabilityTitle } from '../service/OpenPluginService';
import { ReadingLoginCard } from '../components/ReadingLoginCard';
import { FrostedPageHeader } from '../components/FrostedPageHeader';
import { ModelGroup } from '../components/ModelManagementRow';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { AppColor, AppFont, AppRadius, AppSpace, AppTheme } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';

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

  private async remove(): Promise<void> {
    try {
      await this.service.remove(this.pluginId);
      this.navStack.pop();
    } catch (_error) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.comic_plugin_operation_error') });
    }
  }

  @Builder
  private link(label: ResourceStr, capability: string, action: string, panel?: QyPanel): void {
    Row() {
      Text(label).fontSize(AppFont.BodyL).fontColor(AppTheme.TextPrimary).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(20).fontColor([AppTheme.TextTertiary]).width(28)
    }.width('100%').constraintSize({ minHeight: 48 }).padding({ left: AppSpace.Md, right: AppSpace.Xs })
      .enabled(this.pack?.active === true).opacity(this.pack?.active ? 1 : 0.4)
      .onClick((): void => {
        if (panel) this.navStack.pushPathByName('qyPanel', new QyPanelRoute(this.pluginId, panel));
        else this.open(capability, action);
      })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Scroll() {
        Column() {
          if (this.pack) {
            if (this.pluginId === 'io.yg.weread') {
              ModelGroup({ title: $r('app.string.jtp_account') }) {
                ReadingLoginCard()
              }
            }
            if (this.pack?.account) {
              ModelGroup({ title: $r('app.string.jtp_account') }) {
                Row({ space: AppSpace.Sm }) {
                  Text((this.pack?.accountCookie ?? '').length > 0 ? $r('app.string.jtp_account_logged_in') :
                    $r('app.string.jtp_account_logged_out')).fontSize(AppFont.BodyL)
                    .fontColor(AppTheme.TextPrimary).layoutWeight(1)
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(20).fontColor([AppTheme.TextTertiary])
                }.width('100%').constraintSize({ minHeight: 48 }).padding({ left: AppSpace.Md, right: AppSpace.Xs })
                  .onClick((): void => { this.navStack.pushPathByName('openPluginAccount', this.pluginId); })
              }
            }
            ModelGroup({ title: $r('app.string.jtp_features') }) {
              if (this.pack.qy) {
                ForEach(this.pack.qy.panels, (panel: QyPanel) => {
                  this.link(panel.title, '', '', panel)
                }, (panel: QyPanel): string => panel.action)
                if (this.pack.qy.panels.length === 0) {
                  Text(this.pack.capabilities.join(' · ')).fontColor(AppTheme.TextSecondary).width('100%')
                }
              } else {
                if (this.pluginId === 'io.yg.weread') {
                  this.link($r('app.string.jt_discover'), 'chapterComment', 'discover')
                }
                ForEach(this.pack.capabilities, (key: string) => {
                  if (key === 'rankingStyle') {
                    Text($r('app.string.jtp_ranking_hint')).fontColor(AppTheme.TextSecondary).width('100%')
                  } else if (key === 'bookshelf' || (this.pack?.annotations && key.endsWith('Comment'))) {
                    Text(key === 'bookshelf' ? $r('app.string.jtp_shelf_hint') : $r('app.string.jtp_comment_hint'))
                      .fontColor(AppTheme.TextSecondary).width('100%')
                  } else {
                    this.link(capabilityTitle(key), key, 'home')
                  }
                }, (key: string): string => key)
                if (this.pack.capabilities.includes('chapterComment') && this.pack.script.length > 0) {
                  this.link($r('app.string.jt_settings'), 'chapterComment', 'settings')
                }
              }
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
