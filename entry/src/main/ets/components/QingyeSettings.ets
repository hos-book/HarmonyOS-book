import { QingyeAction, QingyePanelRoute, QingyeSetting, QingyeSettingOption } from '../model/QingyePlugin';
import { OpenPack, OpenPluginService } from '../service/OpenPluginService';
import { QingyeRuntime } from '../service/QingyeRuntime';
import { QingyeWebLogin } from '../service/QingyeWebLogin';
import { QingyeSourceHost } from '../service/QingyeSourceHost';
import { QingyeAudioHost } from '../service/QingyeAudioHost';
import { QingyeAmbientHost } from '../service/QingyeAmbientHost';
import { sendableContextManager } from '@kit.AbilityKit';
import { AppColor, AppFont, AppRadius, AppSpace, AppTheme } from '../theme/Theme';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';

@ObservedV2
class QingyeSettingRow {
  readonly spec: QingyeSetting;
  @Trace value: Object;

  constructor(spec: QingyeSetting, value: Object) {
    this.spec = spec;
    this.value = value;
  }

  options(): SelectOption[] {
    return (this.spec.options ?? []).map((option: QingyeSettingOption): SelectOption => ({ value: option.label }));
  }

  selected(): string[] {
    return Array.isArray(this.value) ? JSON.parse(JSON.stringify(this.value)) : [];
  }

  orderedOptions(): QingyeSettingOption[] {
    const options = this.spec.options ?? [];
    const selected = this.selected();
    const ordered: QingyeSettingOption[] = [];
    for (const key of selected) {
      const option = options.find((item: QingyeSettingOption): boolean => item.value === key);
      if (option) ordered.push(option);
    }
    return ordered.concat(options.filter((item: QingyeSettingOption): boolean => !selected.includes(item.value)));
  }

  toggle(key: string): void {
    const values = this.selected();
    this.value = values.includes(key) ? values.filter((value: string): boolean => value !== key) : values.concat(key);
  }

  move(key: string, direction: number): void {
    const values = this.selected();
    const index = values.indexOf(key);
    const target = index + direction;
    if (index >= 0 && target >= 0 && target < values.length) {
      values.splice(index, 1);
      values.splice(target, 0, key);
      this.value = values;
    }
  }
}

class QingyeSettingsPanel {
  panel: string = '';
  title?: string;
  handler?: string;
  data?: Object;
}

@ComponentV2
export struct QingyeSettings {
  @Require @Param pack: OpenPack;
  @Require @Param navStack: NavPathStack;
  @Local rows: QingyeSettingRow[] = [];
  @Local busy: boolean = true;
  private sourceHost: QingyeSourceHost = new QingyeSourceHost();

  aboutToAppear(): void { this.load(); }

  private async load(): Promise<void> {
    this.busy = true;
    try {
      const manifest = this.pack.qy;
      if (!manifest) return;
      const config: Record<string, Object> = JSON.parse(await QingyeRuntime.invoke(this.pack.id, this.pack.version,
        manifest, 'config.get', []));
      const rows: QingyeSettingRow[] = [];
      for (const setting of manifest.settings ?? []) {
        const value: Object = setting.type === 'secret' ? JSON.parse(await QingyeRuntime.invoke(this.pack.id,
          this.pack.version, manifest, 'secrets.get', [setting.key])) : config[setting.key];
        rows.push(new QingyeSettingRow(setting, value ?? ''));
      }
      this.rows = rows;
    } catch (_error) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.comic_plugin_operation_error') });
    } finally { this.busy = false; }
  }

  private async save(action?: QingyeAction): Promise<void> {
    const manifest = this.pack.qy;
    if (!manifest || this.busy) return;
    this.busy = true;
    try {
      for (const row of this.rows) {
        await QingyeRuntime.invoke(this.pack.id, this.pack.version, manifest,
          row.spec.type === 'secret' ? 'secrets.set' : 'config.set', [row.spec.key, row.value]);
      }
      if (action) {
        const result: Object = JSON.parse(await OpenPluginService.instance.callQingye(this.pack.id, action.handler,
          JSON.stringify({ actionId: action.id }), (name: string, args: Object[]): Promise<string> => this.extension(name, args)));
        this.getUIContext().getPromptAction().showToast({ message: typeof result === 'string' && result.length ? result : action.label });
      } else this.getUIContext().getPromptAction().showToast({ message: $r('app.string.common_done') });
      await this.load();
    } catch (_error) {
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.comic_plugin_operation_error') });
    } finally { this.busy = false; }
  }

  private async extension(name: string, args: Object[]): Promise<string> {
    if (name.startsWith('audio.player.')) return QingyeAudioHost.invoke(this.pack, name, args);
    if (name.startsWith('audio.ambient.')) {
      const context = sendableContextManager.convertToUIAbilityContext(sendableContextManager.convertFromContext(this.getUIContext().getHostContext()!));
      return QingyeAmbientHost.invoke(this.pack, context, name, args);
    }
    if (name.startsWith('source.')) return this.sourceHost.invoke(this.navStack, name, args);
    if (this.pack.qy && (name === 'ui.loginWeb' || name === 'ui.verifyWeb')) {
      return QingyeWebLogin.request(this.navStack, this.pack.qy, name, args[0]);
    }
    if (name === 'ui.toast') {
      this.getUIContext().getPromptAction().showToast({ message: String(args[0]) });
      return 'null';
    }
    if (name === 'ui.openPanel') {
      const spec: QingyeSettingsPanel = JSON.parse(JSON.stringify(args[0]));
      const route = new QingyePanelRoute();
      route.id = this.pack.id;
      route.panel = spec.panel;
      route.title = spec.title ?? this.pack.name;
      route.handler = spec.handler ?? '';
      route.input = JSON.stringify(spec.data ?? {});
      this.navStack.pushPathByName('qingyePanel', route);
      return 'true';
    }
    throw new Error('plugin_method: ' + name);
  }

  @Builder
  private setting(row: QingyeSettingRow) {
    Column({ space: AppSpace.Xs }) {
      Row() {
        Text(row.spec.label).fontSize(AppFont.BodyL).fontColor(AppTheme.TextPrimary).layoutWeight(1)
        if (row.spec.type === 'boolean') {
          Toggle({ type: ToggleType.Switch, isOn: Boolean(row.value) }).selectedColor(AppColor.Brand)
            .onChange((value: boolean): void => { row.value = value; })
        }
      }.width('100%')
      if (row.spec.description) {
        Text(row.spec.description).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary).width('100%')
      }
      if (row.spec.type === 'select') {
        Select(row.options()).width('100%')
          .selected((row.spec.options ?? []).findIndex((option: QingyeSettingOption): boolean => option.value === row.value))
          .value((row.spec.options ?? []).find((option: QingyeSettingOption): boolean => option.value === row.value)?.label ?? '')
          .onSelect((index: number): void => { row.value = (row.spec.options ?? [])[index].value; })
      } else if (row.spec.type === 'slider') {
        Text(String(row.value) + (row.spec.unit ?? '')).fontSize(AppFont.Body).fontColor(AppTheme.TextSecondary)
        Slider({ value: Number(row.value), min: row.spec.min ?? 0, max: row.spec.max ?? 100, step: row.spec.step ?? 1 })
          .selectedColor(AppColor.Brand).blockColor(AppColor.Brand).width('100%')
          .onChange((value: number): void => { row.value = value; })
      } else if (row.spec.type === 'textarea') {
        TextArea({ text: String(row.value), placeholder: row.spec.placeholder ?? '' }).width('100%').height(100)
          .onChange((value: string): void => { row.value = value; })
      } else if (row.spec.type === 'multiselect' || row.spec.type === 'sortable') {
        ForEach(row.orderedOptions(), (option: QingyeSettingOption) => {
          Row({ space: AppSpace.Sm }) {
            if (row.spec.type === 'multiselect' || row.spec.toggleable !== false) {
              Checkbox().select(row.selected().includes(option.value)).selectedColor(AppColor.Brand)
                .onChange((): void => { row.toggle(option.value); })
            }
            Text(option.label).fontColor(AppTheme.TextPrimary).layoutWeight(1)
            if (row.spec.type === 'sortable' && row.selected().includes(option.value)) {
              Button({ type: ButtonType.Circle }) { SymbolGlyph($r('sys.symbol.chevron_up')).fontSize(16) }
                .width(32).height(32).backgroundColor(Color.Transparent).onClick((): void => { row.move(option.value, -1); })
              Button({ type: ButtonType.Circle }) { SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(16) }
                .width(32).height(32).backgroundColor(Color.Transparent).onClick((): void => { row.move(option.value, 1); })
            }
          }.width('100%')
        }, (option: QingyeSettingOption): string => option.value)
      } else if (row.spec.type !== 'boolean') {
        TextInput({ text: String(row.value), placeholder: row.spec.placeholder ?? '' }).width('100%')
          .type(row.spec.type === 'secret' ? InputType.Password : InputType.Normal)
          .onChange((value: string): void => { row.value = value; })
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(AppSpace.Md)
  }

  build() {
    Column({ space: AppSpace.Xs }) {
      Text($r('app.string.jt_settings')).fontSize(AppFont.Body).fontColor(AppTheme.TextSecondary)
        .width('100%').padding({ left: AppSpace.Sm, top: AppSpace.Md })
      Column() {
        ForEach(this.rows, (row: QingyeSettingRow) => {
          this.setting(row)
        }, (row: QingyeSettingRow): string => row.spec.key)
        if (this.rows.length > 0) {
          Button($r('app.string.common_save')).backgroundColor(AppColor.Brand).width('90%')
            .margin({ top: AppSpace.Sm, bottom: AppSpace.Md }).onClick((): void => { this.save(); })
        }
        ForEach(this.pack.qy?.actions ?? [], (action: QingyeAction) => {
          Button(action.label).backgroundColor(Color.Transparent).fontColor(AppColor.Brand).width('100%')
            .enabled(this.pack.active).onClick((): void => { this.save(action); })
        }, (action: QingyeAction): string => action.id)
      }.width('100%').borderRadius(AppRadius.Lg).backgroundColor(SecondaryPageTheme.surface()).enabled(!this.busy)
    }.width('100%')
  }
}
