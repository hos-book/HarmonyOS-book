import { common, sendableContextManager } from '@kit.AbilityKit';
import { PluginDefinition, PluginGroup, PluginRegistry } from '../service/PluginRegistry';
import { RuleSourceImportQueue } from '../service/rulesource/RuleSourceImportQueue';
import { PluginManager } from '../service/PluginManager';
import { OpenPack, OpenPluginService } from '../service/OpenPluginService';
import { AppLocale } from '../utils/AppLocale';
import { PluginFilePicker, PluginImportItem, PluginPackage } from '../service/PluginFilePicker';
import { AiModelPackService } from '../service/AiModelPackService';
import { FrostedPageHeader } from '../components/FrostedPageHeader';
import { InfinityLoadingIndicator } from '../components/InfinityLoadingIndicator';
import { ModelGroup } from '../components/ModelManagementRow';
import { PluginManagementItem } from '../components/PluginManagementItem';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { AppColor, AppFont, AppSpace, AppTheme } from '../theme/Theme';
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
  @Local loading: boolean = true;
  @Local failed: boolean = false;
  @Local operation: 'idle' | 'files' | 'toggle' = 'idle';
  @Local showBundle: boolean = false;
  @Local items: PluginImportItem[] = [];
  @Local selected: PluginImportItem[] = [];
  @Local current: number = 0;

  aboutToAppear(): void {
    this.load();
  }

  aboutToDisappear(): void { this.manager.close(); }

  private ability(): common.UIAbilityContext {
    const context = this.getUIContext().getHostContext()!;
    return sendableContextManager.convertToUIAbilityContext(sendableContextManager.convertFromContext(context));
  }

  private async load(): Promise<void> {
    this.loading = true;
    try {
      await this.manager.initialize(this.ability());
      this.failed = false;
    } catch (_error) { this.failed = true; }
    finally { this.loading = false; }
  }

  private toast(message: ResourceStr): void { this.getUIContext().getPromptAction().showToast({ message }); }

  private async importFiles(expected?: PluginDefinition, part: string = ''): Promise<void> {
    if (this.operation !== 'idle') return;
    this.operation = 'files';
    try {
      const ui = this.ability();
      const uris = await PluginFilePicker.pick(ui, expected, part);
      const items: PluginImportItem[] = [];
      const packs: PluginPackage[] = [];
      for (const uri of uris) {
        const pack = await PluginFilePicker.identify(uri, expected ? undefined : items);
        if (pack) {
          if (expected && pack.entry.id !== expected.id) throw new Error('plugin_id');
          packs.push(pack);
        }
      }
      if (items.length > 0) {
        for (const pack of packs) items.push(await PluginFilePicker.selected(pack));
        this.items = items;
        this.selected = items.slice();
        this.showBundle = true;
      } else if (packs.length > 0) {
        await this.manager.install(ui, packs, part);
        this.toast($r('app.string.comic_plugin_imported'));
      }
    } catch (error) {
      const code = error instanceof Error ? error.message : '';
      if (code === 'model_pack_cancelled') return;
      if (code.startsWith('model_pack_')) this.toast(AiModelPackService.errorMessage(code));
      else if (code === 'matcha_import') this.toast($r('app.string.matcha_operation_failed'));
      else this.toast($r('app.string.comic_plugin_import_error'));
    } finally { this.operation = 'idle'; }
  }

  @Monitor('externalImports.revision', 'operation', 'loading', 'showBundle')
  private async processImports(): Promise<void> {
    if (this.loading || this.failed || this.operation !== 'idle' || this.showBundle ||
      !this.externalImports.hasPending() || !this.externalImports.tryBegin()) return;
    this.finishEditing();
    try {
      while (this.externalImports.hasPending() && !this.showBundle) {
        const uri = this.externalImports.take();
        if (uri) await this.importExternalFile(uri);
      }
    } finally { this.externalImports.finish(); }
  }

  private async importExternalFile(uri: string): Promise<void> {
    if (this.operation !== 'idle') return;
    this.operation = 'files';
    try {
      const ui = this.ability();
      const items: PluginImportItem[] = [];
      const pack = await PluginFilePicker.identify(uri, items);
      if (items.length) {
        this.items = items;
        this.selected = items.slice();
        this.showBundle = true;
      } else if (pack) {
        await this.manager.install(ui, [pack]);
        this.toast($r('app.string.comic_plugin_imported'));
      }
    } catch (_error) {
      this.toast($r('app.string.comic_plugin_import_error'));
    } finally { this.operation = 'idle'; }
  }

  private async importBundle(): Promise<void> {
    if (this.operation !== 'idle') return;
    this.operation = 'files';
    this.showBundle = false;
    const ui = this.ability();
    let failed = 0;
    try {
      for (const item of this.selected) {
        this.current++;
        try {
          await item.importWith(ui.cacheDir, (pack: PluginPackage): Promise<void> => this.manager.install(ui, [pack]));
        } catch (_error) { failed++; }
      }
      this.toast($r('app.string.bundle_result', this.selected.length - failed, failed));
    } finally {
      this.current = 0;
      this.operation = 'idle';
      this.items = [];
      this.selected = [];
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
    } finally { this.operation = 'idle'; }
  }

  private async editOpen(id: string, active: boolean): Promise<void> {
    if (this.operation !== 'idle') return;
    this.operation = 'toggle';
    try {
      await this.openPlugins.activate(id, active);
    } catch (_error) { this.toast($r('app.string.comic_plugin_operation_error')); }
    finally { this.operation = 'idle'; }
  }

  @Computed
  get removableIds(): string[] {
    const ids = this.openPlugins.packs.map((pack: OpenPack): string => 'open:' + pack.id);
    for (const group of PluginRegistry.groups) {
      for (const entry of group.entries) {
        if (this.manager.removable(entry)) ids.push(entry.id);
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

  private explain(pack: OpenPack): void {
    const lines = [AppLocale.text($r('app.string.jtp_version'), pack.version)];
    const hosts = pack.host ? [pack.host] : [];
    hosts.push(...(pack.commentHosts ?? []));
    if (hosts.length) lines.push(AppLocale.text($r('app.string.jtp_host'), hosts.join(', ')));
    if (pack.storage) lines.push(AppLocale.text($r('app.string.jtp_storage')));
    this.getUIContext().showAlertDialog({
      title: pack.name, message: lines.join('\n\n'),
      confirm: { value: $r('app.string.common_ok'), action: (): void => {} }
    });
  }

  @Builder
  private openRow(pack: OpenPack): void {
    Row({ space: AppSpace.Sm }) {
      Text(pack.name).fontSize(AppFont.BodyL).fontWeight(FontWeight.Medium).fontColor(AppTheme.TextPrimary)
        .layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.exclamationmark_circle')).fontSize(18).fontColor([AppTheme.TextSecondary])
      }.width(36).height(36).backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.jtp_info')).onClick((): void => this.explain(pack))
      Toggle({ type: ToggleType.Switch, isOn: pack.active }).selectedColor(AppColor.Brand)
        .width(36).height(22).enabled(this.operation === 'idle').accessibilityText(pack.name)
        .onChange((active: boolean): void => { this.editOpen(pack.id, active); })
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([AppTheme.TextTertiary]).width(28)
    }.width('100%').constraintSize({ minHeight: 48 }).padding({ left: AppSpace.Md, right: AppSpace.Xs })
      .onClick((): void => { this.navStack.pushPathByName('openPluginDetail', pack.id); })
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

  build() {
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
            if (this.openPlugins.packs.length > 0) {
              ModelGroup({ title: $r('app.string.jtp_title') }) {
                ForEach(this.openPlugins.packs, (pack: OpenPack) => {
                  if (this.editing) {
                    this.selectionRow('open:' + pack.id, pack.name)
                  } else {
                    this.openRow(pack)
                  }
                }, (pack: OpenPack): string => JSON.stringify([pack.id, pack.version, String(pack.active), pack.name,
                  pack.host, pack.commentHosts?.join(','), String(pack.storage), pack.capabilities.join(',')]))
              }
            }
            ForEach(PluginRegistry.groups, (group: PluginGroup): void => {
              if (this.manager.hasEntries(group)) {
                ModelGroup({ title: group.title }) {
                  ForEach(group.entries, (entry: PluginDefinition): void => {
                    if (this.editing && this.manager.visible(entry)) {
                      this.selectionRow(entry.id, entry.title)
                    } else if (this.manager.visible(entry)) {
                      PluginManagementItem({ entry, manager: this.manager, navStack: this.navStack,
                        blocked: this.operation === 'files', switching: this.operation === 'toggle',
                        onImport: (part: string): void => { this.importFiles(entry, part); },
                        onActive: (active: boolean, part: string): void => { this.change(entry, part, active); },
                        onRemove: (part: string): void => { this.change(entry, part); } })
                    }
                  }, (entry: PluginDefinition): string => entry.id)
                }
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
            .enabled(this.operation !== 'files' && !this.loading && !this.failed)
            .onClick((): void => { this.importFiles(); }).id('model-management-import')
            .bindSheet($$this.showBundle, this.bundleSheet(), {
              height: SheetSize.LARGE, preferType: SheetType.BOTTOM, dragBar: true, showClose: false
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
}
