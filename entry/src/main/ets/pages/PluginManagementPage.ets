import { QyPanelRoute } from './QyPanelPage';
import { common, sendableContextManager } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { PluginDefinition, PluginGroup, PluginRegistry } from '../service/PluginRegistry';
import { RuleSourceImportQueue } from '../service/rulesource/RuleSourceImportQueue';
import { PluginManager } from '../service/PluginManager';
import { OpenPack, OpenPluginService } from '../service/OpenPluginService';
import { AppLocale } from '../utils/AppLocale';
import { PluginFilePicker, PluginImportItem, PluginPackage } from '../service/PluginFilePicker';
import { PluginNetworkDownload } from '../service/PluginNetworkDownload';
import { AiModelPackService } from '../service/AiModelPackService';
import { FrostedPageHeader } from '../components/FrostedPageHeader';
import { InfinityLoadingIndicator } from '../components/InfinityLoadingIndicator';
import { PluginManagementItem } from '../components/PluginManagementItem';
import { ProfileMenuDestination } from '../components/ProfileMenuDestination';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { AppColor, AppFont, AppMaterial, AppRadius, AppSpace, AppTheme } from '../theme/Theme';
import { PlatformCompat } from '../utils/PlatformCompat';
import { WindowUtils } from '../utils/WindowUtils';

@ComponentV2
export struct PluginManagementPage {
  @Param navStack: NavPathStack = new NavPathStack();
  @Param profileRoot: boolean = false;
  @Local externalImports: RuleSourceImportQueue = RuleSourceImportQueue.plugins;
  @Local editing: boolean = false;
  @Local checked: string[] = [];
  @Local headerHeight: number = WindowUtils.getStatusBarHeightVp() + 56;
  @Local manager: PluginManager = new PluginManager();
  @Local openPlugins: OpenPluginService = OpenPluginService.instance;
  @Local visibleIds: string[] = [];
  @Local activeIds: string[] = [];
  @Local loading: boolean = true;
  @Local failed: boolean = false;
  @Local operation: 'idle' | 'files' | 'toggle' | 'download' = 'idle';
  @Local showNetworkImport: boolean = false;
  @Local networkAddress: string = '';
  @Local downloadReceived: number = 0;
  @Local downloadTotal: number = 0;
  @Local downloadTarget: string = '';
  @Local showBundle: boolean = false;
  @Local items: PluginImportItem[] = [];
  @Local selected: PluginImportItem[] = [];
  @Local current: number = 0;
  private pageVisible: boolean = false;
  private networkDownload: PluginNetworkDownload = new PluginNetworkDownload();
  private networkPath: string = '';
  private networkDialogId: number = -1;
  private downloadDialogId: number = -1;

  @Local openIds: string[] = [];
  @Local openById: Map<string, OpenPack> = new Map<string, OpenPack>();

  aboutToAppear(): void {
    this.load();
  }

  aboutToDisappear(): void {
    this.onPageHidden();
    this.manager.close();
  }

  private onPageShown(): void {
    this.pageVisible = true;
    if (!this.loading && !this.failed) {
      this.manager.refreshStatus(this.ability());
      this.refreshList();
    }
    this.processImports();
  }

  private onPageHidden(): void {
    this.pageVisible = false;
    this.closeNetworkImport();
    this.closeDownloadProgress();
    if (this.operation === 'download') this.networkDownload.cancel();
    if (this.operation === 'idle' && this.networkPath) {
      this.discardBundle();
      this.showBundle = false;
    }
  }

  private ability(): common.UIAbilityContext {
    const context = this.getUIContext().getHostContext()!;
    return sendableContextManager.convertToUIAbilityContext(sendableContextManager.convertFromContext(context));
  }

  private async load(): Promise<void> {
    this.loading = true;
    try {
      await this.manager.initialize(this.ability());
      this.refreshList();
      this.failed = false;
    } catch (_error) { this.failed = true; }
    finally {
      this.loading = false;
      this.processImports();
    }
  }

  private toast(message: ResourceStr): void { this.getUIContext().getPromptAction().showToast({ message }); }

  private refreshList(): void {
    const visible: string[] = [];
    const active: string[] = [];
    const byId = new Map<string, OpenPack>();
    for (const pack of this.openPlugins.packs) {
      byId.set(pack.id, pack);
      if (pack.active) active.push('open:' + pack.id);
    }
    this.openById = byId;
    this.openIds = Array.from(byId.keys());
    for (const group of PluginRegistry.groups) {
      for (const entry of group.entries) {
        if (this.manager.visible(entry)) {
          visible.push(entry.id);
          if (this.manager.active(entry)) active.push(entry.id);
        }
      }
    }
    this.visibleIds = visible;
    this.activeIds = active;
  }

  private async importFiles(expected?: PluginDefinition, part: string = ''): Promise<void> {
    if (this.operation !== 'idle') return;
    this.operation = 'files';
    try {
      const ui = this.ability();
      const uris = await PluginFilePicker.pick(ui, expected, part);
      const items: PluginImportItem[] = [];
      const packs: PluginPackage[] = [];
      let skipped = 0;
      for (const uri of uris) {
        const pack = await PluginFilePicker.identify(uri, expected ? undefined : items);
        if (pack === null) {
          skipped++;
        } else if (pack) {
          if (expected && pack.entry.id !== expected.id) throw new Error('plugin_id');
          packs.push(pack);
        }
      }
      if (items.length > 0) {
        if (skipped > 0) this.toast($r('app.string.plugin_narration_builtin'));
        for (const pack of packs) items.push(await PluginFilePicker.selected(pack));
        this.items = items;
        this.selected = items.slice();
        this.showBundle = true;
      } else if (packs.length > 0) {
        await this.manager.install(ui, packs, part);
        this.toast(skipped > 0 ? $r('app.string.bundle_result_skipped', packs.length, 0, skipped) :
          $r('app.string.comic_plugin_imported'));
      } else if (skipped > 0) {
        this.toast($r('app.string.plugin_narration_builtin'));
      }
    } catch (error) {
      const code = error instanceof Error ? error.message : '';
      if (code === 'model_pack_cancelled') return;
      if (code.startsWith('model_pack_')) this.toast(AiModelPackService.errorMessage(code));
      else if (code === 'matcha_import') this.toast($r('app.string.matcha_operation_failed'));
      else this.toast($r('app.string.comic_plugin_import_error'));
    } finally { this.refreshList(); this.operation = 'idle'; }
  }

  private async openNetworkImport(): Promise<void> {
    if (this.showNetworkImport || this.operation !== 'idle') return;
    this.networkAddress = '';
    this.showNetworkImport = true;
    const prompt = this.getUIContext().getPromptAction();
    try {
      const options: promptAction.CustomDialogOptions = {
        builder: (): void => { this.networkImportDialog(); },
        alignment: DialogAlignment.Center,
        width: Math.min(400, WindowUtils.getWindowWidthVp() - 32),
        cornerRadius: AppRadius.Xl,
        autoCancel: true,
        keyboardAvoidMode: KeyboardAvoidMode.DEFAULT,
        onDidDisappear: (): void => {
          this.networkDialogId = -1;
          this.showNetworkImport = false;
        }
      };
      if (PlatformCompat.immersiveMaterial) {
        options.systemMaterial = AppMaterial.DialogUltraThick;
      } else {
        options.backgroundBlurStyle = BlurStyle.COMPONENT_ULTRA_THICK;
      }
      const dialogId = await prompt.openCustomDialog(options);
      if (this.pageVisible && this.showNetworkImport) {
        this.networkDialogId = dialogId;
      } else {
        prompt.closeCustomDialog(dialogId);
      }
    } catch (_error) {
      this.showNetworkImport = false;
      this.toast($r('app.string.comic_plugin_operation_error'));
    }
  }

  private closeNetworkImport(): void {
    this.showNetworkImport = false;
    if (this.networkDialogId < 0) return;
    try {
      this.getUIContext().getPromptAction().closeCustomDialog(this.networkDialogId);
    } catch (_error) { }
    this.networkDialogId = -1;
  }

  private async clearNetworkFile(): Promise<void> {
    const path = this.networkPath;
    this.networkPath = '';
    if (path) {
      try { await fileIo.unlink(path); } catch (_error) { }
    }
  }

  private discardBundle(): void {
    if (this.operation === 'idle') {
      this.items = [];
      this.selected = [];
      this.clearNetworkFile();
    }
  }

  private async importNetwork(address: string = this.networkAddress.trim()): Promise<void> {
    if (this.operation !== 'idle') return;
    if (!/^https?:\/\/\S+$/i.test(address)) {
      this.toast($r('app.string.plugin_import_invalid_link'));
      return;
    }
    this.operation = 'download';
    this.downloadTarget = this.networkPluginLabel(address);
    this.closeNetworkImport();
    await this.openDownloadProgress();
    this.downloadReceived = 0;
    this.downloadTotal = 0;
    try {
      const ui = this.ability();
      const name = PluginNetworkDownload.fileName(address);
      this.networkPath = `${ui.cacheDir}/${name}`;
      await this.networkDownload.download(ui, address, name, (received: number, total: number): void => {
        this.downloadReceived = received;
        this.downloadTotal = total;
      });
      if (!this.pageVisible) return;
      this.operation = 'files';
      await this.importPackage(ui, fileUri.getUriFromPath(this.networkPath), '', true);
    } catch (error) {
      const code = error instanceof Error ? error.message : '';
      if (code !== 'plugin_download_cancelled' && this.pageVisible) {
        this.toast(this.operation === 'download' ? $r('app.string.plugin_download_failed') :
          $r('app.string.comic_plugin_import_error'));
      }
    } finally {
      this.closeDownloadProgress();
      if (!this.showBundle) await this.clearNetworkFile();
      this.refreshList();
      this.operation = 'idle';
    }
  }

  private async openDownloadProgress(): Promise<void> {
    const prompt = this.getUIContext().getPromptAction();
    try {
      const options: promptAction.CustomDialogOptions = {
        builder: (): void => { this.downloadProgress(); },
        alignment: DialogAlignment.Center,
        width: Math.min(320, WindowUtils.getWindowWidthVp() - 48),
        cornerRadius: AppRadius.Xl,
        autoCancel: false,
        onDidDisappear: (): void => { this.downloadDialogId = -1; }
      };
      if (PlatformCompat.immersiveMaterial) options.systemMaterial = AppMaterial.DialogUltraThick;
      else options.backgroundBlurStyle = BlurStyle.COMPONENT_ULTRA_THICK;
      this.downloadDialogId = await prompt.openCustomDialog(options);
    } catch (_error) { this.downloadDialogId = -1; }
  }

  private closeDownloadProgress(): void {
    if (this.downloadDialogId < 0) return;
    try { this.getUIContext().getPromptAction().closeCustomDialog(this.downloadDialogId); } catch (_error) { }
    this.downloadDialogId = -1;
  }

  private networkPluginLabel(address: string): string {
    const path = address.split(/[?#]/)[0];
    const raw = path.substring(path.lastIndexOf('/') + 1);
    if (raw.length === 0 || /^f[0-9a-z]+$/i.test(raw)) return '轻页插件包';
    try { return decodeURIComponent(raw); } catch (_error) { return raw; }
  }

  @Monitor('externalImports.revision', 'operation', 'loading', 'showBundle', 'showNetworkImport')
  private async processImports(): Promise<void> {
    if (!this.pageVisible || this.loading || this.failed || this.operation !== 'idle' || this.showBundle || this.showNetworkImport ||
      !this.externalImports.hasPending() || !this.externalImports.tryBegin()) return;
    this.finishEditing();
    try {
      while (this.pageVisible && this.externalImports.hasPending() && !this.showBundle) {
        const request = this.externalImports.takeRequest();
        if (request) {
          if (/^https?:\/\//i.test(request.uri)) await this.importNetwork(request.uri);
          else await this.importExternalFile(request.uri, request.fileType);
        }
      }
    } finally { this.externalImports.finish(); }
  }

  private async importExternalFile(uri: string, fileType: string): Promise<void> {
    if (this.operation !== 'idle') return;
    this.operation = 'files';
    try {
      await this.importPackage(this.ability(), uri, fileType);
    } catch (_error) {
      this.toast($r('app.string.comic_plugin_import_error'));
    } finally { this.refreshList(); this.operation = 'idle'; }
  }

  private async importPackage(ui: common.UIAbilityContext, uri: string, fileType: string,
    network: boolean = false): Promise<void> {
    const items: PluginImportItem[] = [];
    const pack = await PluginFilePicker.identify(uri, items, fileType);
    if (network && !this.pageVisible) return;
    if (pack === null) {
      this.toast($r('app.string.plugin_narration_builtin'));
    } else if (items.length) {
      this.items = items;
      this.selected = items.slice();
      this.showBundle = true;
    } else if (pack) {
      await this.manager.install(ui, [pack]);
      this.toast($r('app.string.comic_plugin_imported'));
    }
  }

  private async importBundle(): Promise<void> {
    if (this.operation !== 'idle') return;
    this.operation = 'files';
    this.showBundle = false;
    const ui = this.ability();
    let failed = 0;
    let skipped = 0;
    try {
      for (const item of this.selected) {
        this.current++;
        try {
          const imported = await item.importWith(ui.cacheDir, (pack: PluginPackage): Promise<void> => this.manager.install(ui, [pack]));
          if (!imported) skipped++;
        } catch (_error) { failed++; }
      }
      const imported = this.selected.length - failed - skipped;
      this.toast(skipped > 0 ? $r('app.string.bundle_result_skipped', imported, failed, skipped) :
        $r('app.string.bundle_result', imported, failed));
    } finally {
      this.refreshList();
      this.current = 0;
      await this.clearNetworkFile();
      this.items = [];
      this.selected = [];
      this.operation = 'idle';
    }
  }

  private async change(entry: PluginDefinition, part: string, active?: boolean): Promise<void> {
    if (this.operation !== 'idle') return;
    this.operation = active === undefined ? 'files' : 'toggle';
    try {
      if (active === undefined) await this.manager.remove(this.ability(), entry, part);
      else await this.manager.setActive(this.ability(), entry, active, part);
    } catch (_error) {
      this.toast($r('app.string.comic_plugin_operation_error'));
    } finally { this.refreshList(); this.operation = 'idle'; }
  }

  private async editOpen(id: string, active: boolean): Promise<void> {
    if (this.operation !== 'idle') return;
    this.operation = 'toggle';
    try {
      await this.openPlugins.activate(id, active);
    } catch (_error) { this.toast($r('app.string.comic_plugin_operation_error')); }
    finally { this.refreshList(); this.operation = 'idle'; }
  }

  @Computed
  get removableIds(): string[] {
    const ids = this.openIds.map((id: string): string => 'open:' + id);
    for (const group of PluginRegistry.groups) {
      for (const entry of group.entries) {
        if (this.visibleIds.includes(entry.id) && this.manager.removable(entry)) ids.push(entry.id);
      }
    }
    return ids;
  }

  private finishEditing(): void {
    this.editing = false;
    this.checked = [];
  }

  private selectPlugin(id: string): void {
    this.checked = this.checked.includes(id) ? this.checked.filter((key: string): boolean => key !== id) :
      this.checked.concat(id);
  }

  private async removeChecked(ids: string[]): Promise<void> {
    this.operation = 'files';
    try {
      const openIds = ids.filter((id: string): boolean => id.startsWith('open:'))
        .map((id: string): string => id.slice(5));
      if (openIds.length) await this.openPlugins.removeMany(openIds);
      const context = this.ability();
      for (const id of ids) {
        if (!id.startsWith('open:')) await this.manager.remove(context, PluginRegistry.resolve(id));
      }
    } catch (_error) {
      this.toast($r('app.string.comic_plugin_operation_error'));
    } finally {
      this.refreshList();
      this.finishEditing();
      this.operation = 'idle';
    }
  }

  private confirmRemoval(): void {
    const ids = this.removableIds.filter((id: string): boolean => this.checked.includes(id));
    this.getUIContext().showAlertDialog({
      title: $r('app.string.jtp_remove'), message: $r('app.string.jtp_remove_batch', ids.length),
      primaryButton: { value: $r('app.string.common_cancel'), action: (): void => {} },
      secondaryButton: { value: $r('app.string.common_delete'), action: (): void => { this.removeChecked(ids); } }
    });
  }

  @Builder
  private selectionRow(id: string, name: ResourceStr): void {
    Row({ space: AppSpace.Sm }) {
      Checkbox().select(this.checked.includes(id)).selectedColor(AppColor.Brand)
        .hitTestBehavior(HitTestMode.None)
      Text(name).fontSize(AppFont.BodyL).fontColor(AppTheme.TextPrimary).layoutWeight(1)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').constraintSize({ minHeight: 48 }).padding({ left: AppSpace.Md, right: AppSpace.Md })
      .enabled(this.removableIds.includes(id)).opacity(this.removableIds.includes(id) ? 1 : 0.4)
      .onClick((): void => this.selectPlugin(id))
  }

  private openPlugin(id: string): void {
    const pack = this.openById.get(id);
    const panel = pack?.qy?.panels[0];
    if (pack?.active && panel) this.navStack.pushPathByName('qyPanel', new QyPanelRoute(id, panel));
    else this.navStack.pushPathByName('openPluginDetail', id);
  }

  private explain(pack: OpenPack): void {
    const lines = [AppLocale.text($r('app.string.jtp_version'), pack.version)];
    const hosts = pack.host ? [pack.host] : (pack.qy?.domains ?? []).slice();
    hosts.push(...(pack.commentHosts ?? []));
    if (hosts.length) lines.push(AppLocale.text($r('app.string.jtp_host'), hosts.join(', ')));
    if (pack.storage) lines.push(AppLocale.text($r('app.string.jtp_storage')));
    this.getUIContext().showAlertDialog({
      title: pack.name, message: lines.join('\n\n'),
      confirm: { value: $r('app.string.common_ok'), action: (): void => {} }
    });
  }

  private sizeLabel(size: number): string {
    if (size < 1024) return `${size} B`;
    if (size < 1048576) return `${Math.ceil(size / 1024)} KB`;
    if (size < 1073741824) return `${(size / 1048576).toFixed(1)} MB`;
    return `${(size / 1073741824).toFixed(2)} GB`;
  }

  private selectionSize(): string {
    let total = 0;
    for (const item of this.selected) total += item.size;
    return this.sizeLabel(total);
  }

  @Builder
  private networkImportDialog() {
    Scroll() {
      Column({ space: AppSpace.Md }) {
        Text($r('app.string.plugin_import_network')).fontSize(AppFont.TitleL).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TextPrimary)
        TextInput({ text: this.networkAddress, placeholder: $r('app.string.plugin_import_link_placeholder') })
          .type(InputType.URL).maxLength(8192).height(48).width('100%').fontSize(AppFont.Body)
          .fontColor(AppTheme.TextPrimary).placeholderColor(AppTheme.TextSecondary)
          .backgroundColor(SecondaryPageTheme.surface($r('app.color.source_import_input_background')))
          .borderRadius(AppRadius.Sm).border({ width: 1, color: $r('app.color.source_import_input_border') })
          .caretColor(AppColor.Brand).enterKeyType(EnterKeyType.Done)
          .onChange((value: string): void => { this.networkAddress = value; })
          .onSubmit((): void => { this.importNetwork(); }).id('plugin-network-import-url')
        Row({ space: AppSpace.Sm }) {
          Button($r('app.string.common_cancel'), { type: ButtonType.Normal }).layoutWeight(1).height(44)
            .fontSize(AppFont.Body).fontColor(AppTheme.TextSecondary).borderRadius(AppRadius.Sm)
            .backgroundColor(SecondaryPageTheme.surface(AppTheme.SettingsBackground))
            .onClick((): void => { this.closeNetworkImport(); })
          Button($r('app.string.plugin_import_download'), { type: ButtonType.Normal }).layoutWeight(1).height(44)
            .fontSize(AppFont.Body).fontColor(AppColor.OnBrand).borderRadius(AppRadius.Sm)
            .backgroundColor(AppColor.Brand).enabled(this.networkAddress.trim().length > 0)
            .onClick((): void => { this.importNetwork(); }).id('plugin-network-import-confirm')
        }.width('100%')
      }.width('100%').alignItems(HorizontalAlign.Start).padding(AppSpace.Lg)
    }.width('100%').scrollBar(BarState.Off)
      .constraintSize({ maxHeight: Math.max(160, WindowUtils.getWindowHeightVp() -
        WindowUtils.getStatusBarHeightVp() - WindowUtils.getBottomSafeVp() - 48) })
  }

  @Builder
  private downloadProgress() {
    Column({ space: AppSpace.Md }) {
      Text($r('app.string.plugin_downloading')).fontSize(AppFont.Title).fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.TextPrimary)
      Text($r('app.string.plugin_downloading_target', this.downloadTarget))
        .fontSize(AppFont.Body).fontColor(AppTheme.TextSecondary).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      if (this.downloadTotal > 0) {
        Progress({ value: this.downloadReceived, total: this.downloadTotal, type: ProgressType.Linear })
          .width('100%').constraintSize({ maxWidth: 260 }).color(AppColor.Brand)
        Text($r('app.string.plugin_download_progress', this.sizeLabel(this.downloadReceived),
          this.sizeLabel(this.downloadTotal))).fontColor(AppTheme.TextSecondary)
      } else {
        InfinityLoadingIndicator({ indicatorSize: 32 })
        Text($r('app.string.plugin_download_bytes', this.sizeLabel(this.downloadReceived)))
          .fontColor(AppTheme.TextSecondary)
      }
      Button($r('app.string.common_cancel')).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
        .onClick((): void => { this.networkDownload.cancel(); })
    }.width('100%').padding({ top: AppSpace.Lg, bottom: AppSpace.Md, left: AppSpace.Lg, right: AppSpace.Lg })
      .backgroundColor(SecondaryPageTheme.background(AppTheme.SettingsBackground)).hitTestBehavior(HitTestMode.Default)
  }

  @Builder
  bundleSheet() {
    Column({ space: AppSpace.Sm }) {
      Row() {
        Text($r('app.string.bundle_title', this.items.length)).fontSize(19).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.TextPrimary).layoutWeight(1)
        Button(this.selected.length === this.items.length ? $r('app.string.rule_source_deselect_all') :
          $r('app.string.rule_source_select_all')).backgroundColor(Color.Transparent).fontColor(AppColor.Brand)
          .onClick((): void => { this.selected = this.selected.length === this.items.length ? [] : this.items.slice(); })
      }.width('100%')
      Scroll() {
        Column() {
          ForEach(this.items, (item: PluginImportItem) => {
            Row({ space: AppSpace.Sm }) {
              Checkbox().select(this.selected.includes(item)).selectedColor(AppColor.Brand)
                .hitTestBehavior(HitTestMode.None)
              Text(item.path).layoutWeight(1).fontColor(AppTheme.TextPrimary).maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.sizeLabel(item.size)).fontSize(13).fontColor(AppTheme.TextSecondary)
            }.width('100%').constraintSize({ minHeight: 48 })
              .onClick((): void => {
                this.selected = this.selected.includes(item) ?
                  this.selected.filter((other: PluginImportItem): boolean => other !== item) : this.selected.concat(item);
              })
          }, (item: PluginImportItem): string => item.uri + '|' + item.path)
          Button($r('app.string.bundle_confirm', this.selected.length, this.selectionSize()))
            .width('100%').backgroundColor(AppColor.Brand).enabled(this.selected.length > 0)
            .onClick((): void => { this.importBundle(); }).margin({ top: AppSpace.Md })
        }.padding({ bottom: WindowUtils.getBottomSafeVp() + AppSpace.Md })
      }.layoutWeight(1).align(Alignment.Top)
    }.width('100%').height('100%').padding({ left: AppSpace.Md, right: AppSpace.Md, top: AppSpace.Md })
  }

  @Builder
  private buildContent() {
    Stack({ alignContent: Alignment.Top }) {
      Scroll() {
        Column() {
          if (this.loading) {
            InfinityLoadingIndicator({ indicatorSize: 32 })
          } else if (this.failed) {
            Text($r('app.string.comic_plugin_operation_error')).fontColor(AppTheme.TextSecondary)
            Button($r('app.string.common_retry')).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
              .onClick((): void => { this.load(); })
          } else {
            if (this.openIds.length > 0) {
              Text($r('app.string.jtp_title')).fontSize(AppFont.Body).fontWeight(FontWeight.Medium)
                .fontColor(AppTheme.TextSecondary).width('100%')
                .padding({ left: AppSpace.Sm, top: AppSpace.Md, bottom: AppSpace.Xs })
              Column() {
                ForEach(this.openIds, (id: string): void => {
                    if (this.editing) {
                      this.selectionRow('open:' + id, this.openById.get(id)!.name)
                    } else {
                      Row({ space: AppSpace.Sm }) {
                        Text(this.openById.get(id)?.name ?? '').fontSize(AppFont.BodyL).fontWeight(FontWeight.Medium)
                          .fontColor(AppTheme.TextPrimary).layoutWeight(1).maxLines(2)
                          .textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ minHeight: 48 })
                          .onClick((): void => { this.openPlugin(id); })
                        Button({ type: ButtonType.Circle }) {
                          SymbolGlyph($r('sys.symbol.exclamationmark_circle')).fontSize(18).fontColor([AppTheme.TextSecondary])
                        }.width(36).height(36).backgroundColor(Color.Transparent)
                          .accessibilityText($r('app.string.jtp_info')).onClick((): void => this.explain(this.openById.get(id)!))
                        Toggle({ type: ToggleType.Switch, isOn: this.activeIds.includes('open:' + id) })
                          .selectedColor(AppColor.Brand)
                          .width(36).height(22).enabled(this.operation === 'idle').accessibilityText(this.openById.get(id)?.name ?? '')
                          .onChange((active: boolean): void => {
                            if (active !== this.activeIds.includes('open:' + id)) {
                              this.editOpen(id, active);
                            }
                          })
                        Button({ type: ButtonType.Normal }) {
                          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(20).fontColor([AppTheme.TextTertiary])
                        }.width(28).height(40).padding(0).backgroundColor(Color.Transparent)
                          .accessibilityText(this.openById.get(id)?.name ?? '')
                          .onClick((): void => { this.navStack.pushPathByName('openPluginDetail', id); })
                      }.width('100%').constraintSize({ minHeight: 48 }).padding({ left: AppSpace.Md, right: AppSpace.Xs })
                    }
                  }, (id: string): string => id)
              }.width('100%').borderRadius(AppRadius.Lg).backgroundColor(SecondaryPageTheme.surface())
            }
            ForEach(PluginRegistry.groups, (group: PluginGroup): void => {
              if (group.entries.some((entry: PluginDefinition): boolean => this.visibleIds.includes(entry.id))) {
                Column() {
                  Text(group.title).fontSize(AppFont.Body).fontWeight(FontWeight.Medium)
                    .fontColor(AppTheme.TextSecondary).width('100%')
                    .padding({ left: AppSpace.Sm, top: AppSpace.Md, bottom: AppSpace.Xs })
                  Column() {
                    ForEach(group.entries, (entry: PluginDefinition): void => {
                      if (this.editing && this.visibleIds.includes(entry.id)) {
                        this.selectionRow(entry.id, entry.title)
                      } else if (this.visibleIds.includes(entry.id)) {
                        PluginManagementItem({ entry, manager: this.manager, navStack: this.navStack,
                          active: this.activeIds.includes(entry.id),
                          blocked: this.operation === 'files', switching: this.operation === 'toggle',
                          onImport: (part: string): void => { this.importFiles(entry, part); },
                          onActive: (active: boolean, part: string): void => { this.change(entry, part, active); },
                          onRemove: (part: string): void => { this.change(entry, part); } })
                      }
                    }, (entry: PluginDefinition): string => entry.id)
                  }.width('100%').borderRadius(AppRadius.Lg).backgroundColor(SecondaryPageTheme.surface())
                }.width('100%')
              }
            }, (group: PluginGroup): string => group.id)
          }
        }.width('100%').constraintSize({ maxWidth: 760 }).enabled(this.operation === 'idle')
          .padding({ left: AppSpace.Md, right: AppSpace.Md,
          top: this.headerHeight + AppSpace.Xs, bottom: WindowUtils.getBottomSafeVp() + AppSpace.Md })
      }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
      FrostedPageHeader({ onHeightChange: (height: number): void => { this.headerHeight = height; } }) {
        Row({ space: AppSpace.Sm }) {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).fontColor([AppTheme.TextPrimary])
          }.width(40).height(40).backgroundColor(Color.Transparent)
            .accessibilityText($r('app.string.common_back')).onClick((): void => { this.navStack.pop(); })
            .visibility(this.profileRoot ? Visibility.None : Visibility.Visible)
          Text($r('app.string.plugin_management')).fontSize(AppFont.Title).fontWeight(FontWeight.Bold).fontColor(AppTheme.TextPrimary)
            .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.editing) {
            Button(this.checked.length === this.removableIds.length ? $r('app.string.rule_source_deselect_all') :
              $r('app.string.rule_source_select_all')).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
              .padding({ left: 4, right: 4 })
              .onClick((): void => { this.checked = this.checked.length === this.removableIds.length ? [] : this.removableIds.slice(); })
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.trash')).fontSize(22).fontColor([$r('sys.color.ohos_id_color_warning')])
            }.width(40).height(40).backgroundColor(Color.Transparent).accessibilityText($r('app.string.common_delete'))
              .enabled(this.checked.length > 0).onClick((): void => this.confirmRemoval())
            Button($r('app.string.common_done')).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
              .padding({ left: 4, right: 4 }).onClick((): void => this.finishEditing())
          } else {
            Button({ type: ButtonType.Circle }) {
              SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize(24).fontColor([AppColor.Brand])
            }.width(40).height(40).backgroundColor(Color.Transparent).accessibilityText($r('app.string.common_edit'))
              .enabled(!this.loading && !this.failed && this.removableIds.length > 0)
              .onClick((): void => { this.editing = true; })
          }
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.doc_text_badge_arrow_up')).fontSize(24).fontColor([AppColor.Brand])
          }.width(40).height(40).backgroundColor(Color.Transparent)
            .visibility(this.editing ? Visibility.None : Visibility.Visible)
            .accessibilityText($r('app.string.reading_plugin_import'))
            .enabled(this.operation === 'idle' && !this.loading && !this.failed)
            .id('model-management-import')
            .bindMenu([
              { value: $r('app.string.plugin_import_local'), action: (): void => { this.importFiles(); } },
              { value: $r('app.string.plugin_import_network'), action: (): void => { this.openNetworkImport(); } }
            ])
            .bindSheet($$this.showBundle, this.bundleSheet(), {
              height: SheetSize.LARGE, preferType: SheetType.BOTTOM, dragBar: true, showClose: false,
              onWillDismiss: (action: DismissSheetAction): void => { this.discardBundle(); action.dismiss(); }
            })
        }.width('100%').enabled(this.operation === 'idle').constraintSize({ minHeight: this.profileRoot ? 56 : 0 }).padding({ left: this.profileRoot ? 20 : AppSpace.Sm, right: this.profileRoot ? 60 : AppSpace.Md,
          top: (this.profileRoot ? 0 : WindowUtils.getStatusBarHeightVp()) + AppSpace.Sm, bottom: AppSpace.Sm })
      }
      if (this.current > 0) {
        Column({ space: AppSpace.Md }) {
          InfinityLoadingIndicator({ indicatorSize: 32 })
          Text($r('app.string.bundle_progress', this.current, this.selected.length)).fontColor(AppTheme.TextPrimary)
          Text(this.selected[this.current - 1]?.path ?? '').fontColor(AppTheme.TextSecondary).maxLines(2)
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).padding(AppSpace.Md)
          .backgroundColor(SecondaryPageTheme.background(AppTheme.SettingsBackground)).hitTestBehavior(HitTestMode.Block)
      }
    }.width('100%').height('100%').backgroundColor(SecondaryPageTheme.background(AppTheme.SettingsBackground))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  build() {
    ProfileMenuDestination({ centeredRoot: this.profileRoot, pageBackground: AppTheme.SettingsBackground,
      onPageShown: (): void => this.onPageShown(),
      onPageHidden: (): void => this.onPageHidden() }) {
      this.buildContent()
    }
  }
}
