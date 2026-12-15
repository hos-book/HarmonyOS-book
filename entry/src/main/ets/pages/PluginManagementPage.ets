import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { common, sendableContextManager } from '@kit.AbilityKit';
import { ComicImagePlugin, ComicImagePluginState } from '../model/ComicImagePlugin';
import { ReadingPlugin, ReadingPluginPackage, JIANJIAN_PLUGIN, ROLE_SPEECH_PLUGIN } from '../model/ReadingPlugin';
import { ReadingPluginService } from '../service/ReadingPluginService';
import { PluginFilePicker } from '../service/PluginFilePicker';
import { ShengqiaoPluginService } from '../service/text/ShengqiaoPluginService';
import { TextToSpeechService } from '../service/text/TextToSpeechService';
import { RoleSpeechService } from '../service/text/RoleSpeechService';
import { ComicImagePluginService } from '../service/ComicImagePluginService';
import { FrostedPageHeader } from '../components/FrostedPageHeader';
import { InfinityLoadingIndicator } from '../components/InfinityLoadingIndicator';
import { ModelManagementRow } from '../components/ModelManagementRow';
import { ShengqiaoPluginCard } from '../components/ShengqiaoPluginCard';
import { MatchaModelCard, MatchaModelController } from '../components/MatchaModelCard';
import { AiModelSettingsPage, AiModelPackController } from './AiModelSettingsPage';
import { AppColor, AppFont, AppSpace, AppTheme } from '../theme/Theme';
import { WindowUtils } from '../utils/WindowUtils';

@ComponentV2
struct ComicImagePluginCard {
  @Param plugin: ComicImagePlugin = new ComicImagePlugin('comic-watermarks');
  @Param busy: boolean = false;
  @Event onImport: (id: string) => void = () => {};
  @Event onRemove: (id: string) => void = () => {};
  @Event onActive: (id: string, active: boolean) => void = () => {};

  private showDescription(): void {
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    const resources = context.resourceManager;
    const description = resources.getStringSync(this.plugin.id === 'comic-watermarks' ?
      $r('app.string.comic_plugin_watermarks_hint').id : $r('app.string.comic_plugin_banners_hint').id);
    const status = resources.getStringSync($r('app.string.comic_plugin_installed').id,
      this.plugin.version, Math.round(this.plugin.bytes / 1024));
    const usage = resources.getStringSync($r('app.string.comic_plugin_manage_hint').id);
    this.getUIContext().showAlertDialog({
      title: this.plugin.id === 'comic-watermarks' ? $r('app.string.comic_plugin_watermarks') :
        $r('app.string.comic_plugin_banners'),
      message: `${description}\n\n${status}\n\n${usage}`,
      confirm: { value: $r('app.string.common_ok'), action: (): void => {} }
    });
  }

  build() {
    ModelManagementRow({ itemId: this.plugin.id,
      label: this.plugin.id === 'comic-watermarks' ? $r('app.string.comic_plugin_watermarks') :
        $r('app.string.comic_plugin_banners'),
      blocked: this.busy, removable: true, showSwitch: true,
      switchEnabled: true, active: this.plugin.active, importLabel: $r('app.string.comic_plugin_replace'),
      onInfo: (): void => this.showDescription(),
      onImport: (): void => this.onImport(this.plugin.id),
      onRemove: (): void => this.onRemove(this.plugin.id),
      onActive: (active: boolean): void => this.onActive(this.plugin.id, active) })
  }
}

@ComponentV2
export struct PluginManagementPage {
  @Param navStack: NavPathStack = new NavPathStack();
  @Local headerHeight: number = WindowUtils.getStatusBarHeightVp() + 56;
  @Local state: ComicImagePluginState = ComicImagePluginService.instance.state;
  @Local loading: boolean = true;
  @Local picking: boolean = false;
  @Local failed: boolean = false;
  @Local modelChanging: boolean = false;
  @Local shengqiaoChanging: boolean = false;
  @Local matchaChanging: boolean = false;
  private service: ComicImagePluginService = ComicImagePluginService.instance;
  private reading: ReadingPluginService = ReadingPluginService.instance;
  private modelController: AiModelPackController = new AiModelPackController();
  private matchaController: MatchaModelController = new MatchaModelController();
  @Local assistant: ReadingPlugin = this.reading.jianjian;
  @Local roles: ReadingPlugin = this.reading.roles;

  @Computed
  get busy(): boolean {
    return this.picking || this.state.busyId.length > 0 || this.modelChanging || this.shengqiaoChanging || this.matchaChanging;
  }

  aboutToAppear(): void { this.load(); }

  private async load(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    this.loading = true;
    try {
      await this.reading.initialize(context);
      await this.service.initialize(context);
      this.failed = false;
    }
    catch (_error) { this.failed = true; }
    finally { this.loading = false; }
  }

  private toast(message: Resource): void { this.getUIContext().getPromptAction().showToast({ message }); }

  private async importFiles(expectedId: string = ''): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!context || this.busy) return;
    this.picking = true;
    try {
      const ui = sendableContextManager.convertToUIAbilityContext(sendableContextManager.convertFromContext(context));
      const uris = await PluginFilePicker.pick(ui, expectedId.length > 0);
      const voices: string[] = [];
      for (const uri of uris) {
        const type = await PluginFilePicker.identify(uri);
        if (type === 'plugin') await this.installPlugin(ui, uri, expectedId);
        else if (type === 'matcha') voices.push(uri);
        else await this.modelController.importFile?.(type, uri);
      }
      if (voices.length > 0) await this.matchaController.importFiles?.(voices);
    } catch (_error) { this.toast($r('app.string.comic_plugin_import_error')); }
    finally { this.picking = false; }
  }

  private async installPlugin(ui: common.UIAbilityContext, uri: string, expectedId: string): Promise<void> {
    const raw = await PluginFilePicker.readPlugin(uri);
    const pack: ReadingPluginPackage = JSON.parse(raw);
    if (expectedId && expectedId !== pack.id) throw new Error('plugin_id');
    if (pack.id === JIANJIAN_PLUGIN || pack.id === ROLE_SPEECH_PLUGIN) {
      await this.reading.install(pack);
    } else if (pack.id === 'shengqiao') {
      const speech = TextToSpeechService.getInstance();
      await speech.initialize(ui);
      await ShengqiaoPluginService.instance.install(JSON.parse(raw));
      await speech.refreshShengqiaoVoices(true);
    } else {
      await this.service.install(pack.id, JSON.parse(raw));
    }
    this.toast($r('app.string.comic_plugin_imported'));
  }

  private async changeReadingPlugin(plugin: ReadingPlugin, active?: boolean): Promise<void> {
    this.picking = true;
    try {
      const changingRoles = plugin.id === ROLE_SPEECH_PLUGIN && plugin.active !== (active === true);
      if (active === undefined) await this.reading.remove(plugin);
      else await this.reading.setActive(plugin, active);
      if (changingRoles) {
        const roles = RoleSpeechService.getInstance();
        roles.cancel();
        const speech = TextToSpeechService.getInstance();
        if (speech.state.active) await speech.refreshRoleSpeech(speech.state.playing || speech.state.loading);
      }
    } catch (_error) { this.toast($r('app.string.comic_plugin_operation_error')); }
    finally { this.picking = false; }
  }

  private pluginInfo(plugin: ReadingPlugin, title: Resource): void {
    const resources = this.getUIContext().getHostContext()?.resourceManager;
    if (!resources) return;
    const description = resources.getStringSync(plugin.id === JIANJIAN_PLUGIN ?
      $r('app.string.reading_plugin_assistant_hint').id : $r('app.string.reading_plugin_roles_hint').id);
    const status = resources.getStringSync($r('app.string.reading_plugin_version').id, plugin.pack?.version);
    this.getUIContext().showAlertDialog({ title, message: description + '\n\n' + status,
      confirm: { value: $r('app.string.common_ok'), action: (): void => {} } });
  }

  @Builder
  private readingRow(plugin: ReadingPlugin, label: Resource) {
    ModelManagementRow({ itemId: plugin.id, label, blocked: this.busy, showSwitch: true,
      removable: true, switchEnabled: true, active: plugin.active, importLabel: $r('app.string.comic_plugin_replace'),
      onInfo: (): void => this.pluginInfo(plugin, label),
      onImport: (): void => { this.importFiles(plugin.id); },
      onRemove: (): void => { this.changeReadingPlugin(plugin); },
      onActive: (active: boolean): void => { this.changeReadingPlugin(plugin, active); } })
  }

  private async removePlugin(id: string): Promise<void> {
    try { await this.service.remove(id); }
    catch (_error) { this.toast($r('app.string.comic_plugin_operation_error')); }
  }

  private async setActive(id: string, active: boolean): Promise<void> {
    try { await this.service.setActive(id, active); }
    catch (_error) { this.toast($r('app.string.comic_plugin_operation_error')); }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Scroll() {
        Column({ space: AppSpace.Xs }) {
          if (this.loading) {
            InfinityLoadingIndicator({ indicatorSize: 32 })
          } else if (this.failed) {
            Text($r('app.string.comic_plugin_operation_error')).fontColor(AppTheme.TextSecondary)
          } else {
            if (this.assistant.pack) {
              this.readingRow(this.assistant, $r('app.string.reading_plugin_assistant'))
            }
            if (this.roles.pack) {
              this.readingRow(this.roles, $r('app.string.role_speech_title'))
            }
            ForEach(this.state.plugins, (plugin: ComicImagePlugin): void => {
              if (plugin.installed) {
                ComicImagePluginCard({ plugin, busy: this.busy,
                  onImport: (id: string): void => { this.importFiles(id); },
                  onRemove: (id: string): void => { this.removePlugin(id); },
                  onActive: (id: string, active: boolean): void => { this.setActive(id, active); } })
              }
            }, (plugin: ComicImagePlugin): string => plugin.id)
          }
          AiModelSettingsPage({ controller: this.modelController,
            blocked: this.picking || this.state.busyId.length > 0 || this.shengqiaoChanging || this.matchaChanging,
            onChanging: (changing: boolean): void => { this.modelChanging = changing; } })
          MatchaModelCard({ navStack: this.navStack, controller: this.matchaController,
            blocked: this.picking || this.state.busyId.length > 0 || this.modelChanging || this.shengqiaoChanging,
            onChanging: (changing: boolean): void => { this.matchaChanging = changing; } })
          ShengqiaoPluginCard({ navStack: this.navStack,
            onImport: (): void => { this.importFiles('shengqiao'); },
            blocked: this.picking || this.state.busyId.length > 0 || this.modelChanging || this.matchaChanging,
            onChanging: (changing: boolean): void => { this.shengqiaoChanging = changing; } })
        }.width('100%').constraintSize({ maxWidth: 760 }).padding({ left: AppSpace.Md, right: AppSpace.Md,
          top: this.headerHeight + AppSpace.Xs, bottom: WindowUtils.getBottomSafeVp() + AppSpace.Md })
      }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
      FrostedPageHeader({ onHeightChange: (height: number): void => { this.headerHeight = height; } }) {
        Row({ space: AppSpace.Sm }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).fontColor([AppTheme.TextPrimary])
          }.width(40).height(40).backgroundColor(Color.Transparent)
            .accessibilityText($r('app.string.common_back')).onClick((): void => { this.navStack.pop(); })
          Text($r('app.string.plugin_management')).fontSize(AppFont.Title).fontWeight(FontWeight.Bold).fontColor(AppTheme.TextPrimary)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.doc_text_badge_arrow_up')).fontSize(24).fontColor([AppColor.Brand])
          }.width(40).height(40).backgroundColor(Color.Transparent)
            .accessibilityText($r('app.string.reading_plugin_import'))
            .enabled(!this.busy && !this.loading && !this.failed)
            .onClick((): void => { this.importFiles(); }).id('model-management-import')
        }.width('100%').padding({ left: AppSpace.Sm, right: AppSpace.Md,
          top: WindowUtils.getStatusBarHeightVp() + AppSpace.Sm, bottom: AppSpace.Sm })
      }
    }.width('100%').height('100%').backgroundColor(SecondaryPageTheme.background(AppTheme.SettingsBackground))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
