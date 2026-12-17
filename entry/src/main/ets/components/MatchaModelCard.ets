import { sendableContextManager } from '@kit.AbilityKit';
import { MATCHA_MODEL_IDS, MatchaInstalledModel, MatchaModelState } from '../model/MatchaTts';
import { MatchaModelService } from '../service/text/MatchaModelService';
import { MatchaTtsService } from '../service/text/MatchaTtsService';
import { TextToSpeechService } from '../service/text/TextToSpeechService';
import { PlaybackCoordinator } from '../service/PlaybackCoordinator';
import { SecondaryPageTheme } from '../theme/SecondaryPageTheme';
import { AppColor, AppFont, AppRadius, AppSpace, AppTheme } from '../theme/Theme';
import { ModelManagementRow } from './ModelManagementRow';

export class MatchaModelController {
  importFiles?: (uris: string[], batch?: boolean) => Promise<boolean>;
}

@ComponentV2
export struct MatchaModelCard {
  @Param navStack: NavPathStack = new NavPathStack();
  @Param controller: MatchaModelController = new MatchaModelController();
  @Param blocked: boolean = false;
  @Event onChanging: (changing: boolean) => void = () => {};
  @Local state: MatchaModelState = MatchaModelService.instance.state;
  @Local expanded: boolean = false;
  private service: MatchaModelService = MatchaModelService.instance;

  aboutToAppear(): void {
    this.controller.importFiles = (uris: string[], batch?: boolean): Promise<boolean> =>
      this.change('import', '', true, uris, batch);
    this.load();
  }

  aboutToDisappear(): void { this.controller.importFiles = undefined; }

  private async load(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!context) return;
    try { await this.service.initialize(context); }
    catch (_error) { this.state.result = $r('app.string.matcha_operation_failed'); }
  }

  private async change(action: string, id: string = '', enabled: boolean = true, uris: string[] = [],
    batch: boolean = false): Promise<boolean> {
    const context = this.getUIContext().getHostContext();
    if (!context || (this.blocked && uris.length === 0) || this.state.busy) return false;
    this.onChanging(true);
    try {
      const ability = sendableContextManager.convertToUIAbilityContext(sendableContextManager.convertFromContext(context));
      const speech = TextToSpeechService.getInstance();
      await speech.initialize(ability);
      const beforeChange = async (): Promise<void> => {
        PlaybackCoordinator.stopPreview?.();
        speech.pause();
        await MatchaTtsService.instance.release();
      };
      if (action === 'remove') {
        await beforeChange();
        await this.service.remove(id);
        await speech.refreshMatchaVoices();
      } else if (action === 'enabled') {
        await beforeChange();
        await this.service.setEnabled(id, enabled);
        const enabledIds = enabled ? this.state.models.filter((model: MatchaInstalledModel): boolean => !id || model.id === id)
          .map((model: MatchaInstalledModel): string => model.id) : [];
        await speech.refreshMatchaVoices(enabledIds);
      } else {
        const result = await this.service.importFiles(ability, beforeChange, id, uris);
        if (result.imported.length > 0) await speech.refreshMatchaVoices(result.imported);
        else if (result.failed > 0 && !batch) this.getUIContext().getPromptAction().showToast({ message: this.state.result });
        if (result.failed > 0) return false;
      }
      this.expanded = true;
      return true;
    } catch (_error) {
      if (!batch) this.getUIContext().getPromptAction().showToast({ message: $r('app.string.matcha_operation_failed') });
      return false;
    } finally { this.onChanging(false); }
  }

  private confirmRemove(model: MatchaInstalledModel | null = null): void {
    this.getUIContext().showAlertDialog({ title: $r('app.string.model_pack_delete'),
      message: model === null ? $r('app.string.matcha_remove_all_hint', this.state.models.length) :
        $r('app.string.matcha_remove_hint', model.name),
      primaryButton: { value: $r('app.string.common_cancel'), action: (): void => {} },
      secondaryButton: { value: $r('app.string.common_delete'), action: (): void => { this.change('remove', model?.id ?? ''); } } });
  }

  private info(model: MatchaInstalledModel | null = null): void {
    this.getUIContext().showAlertDialog({ title: model?.name ?? $r('app.string.matcha_title'),
      message: model === null ? $r('app.string.matcha_description') :
        $r('app.string.matcha_model_info', model.name, Math.round(model.bytes / 1024 / 1024)),
      confirm: { value: $r('app.string.common_ok'), action: (): void => {} } });
  }

  private installedSize(): number {
    return Math.round(this.state.models.reduce((sum: number, model: MatchaInstalledModel): number => sum + model.bytes, 0) / 1024 / 1024);
  }

  private models(): MatchaInstalledModel[] {
    return this.state.models.slice().sort((left: MatchaInstalledModel, right: MatchaInstalledModel): number =>
      MATCHA_MODEL_IDS.indexOf(left.id) - MATCHA_MODEL_IDS.indexOf(right.id));
  }

  private groupEnabled(): boolean {
    return this.state.models.some((model: MatchaInstalledModel): boolean => model.enabled);
  }

  build() {
    if (this.state.models.length > 0) {
      this.installedCard()
    } else if (this.state.busy && this.state.total > 0) {
      Text($r('app.string.matcha_importing', this.state.current, this.state.total))
        .fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
    }
  }

  @Builder
  private installedCard() {
    Column() {
      ModelManagementRow({ itemId: 'matcha', label: $r('app.string.matcha_title'), grouped: true,
        blocked: this.blocked || !this.state.ready || this.state.busy, expandable: true, expanded: this.expanded,
        removable: true, showSwitch: true, switchEnabled: true,
        active: this.groupEnabled(),
        processing: this.state.busy,
        status: this.state.total > 0 ? $r('app.string.matcha_importing', this.state.current, this.state.total) : '',
        onInfo: (): void => this.info(), onImport: (): void => { this.change('import'); },
        onRemove: (): void => this.confirmRemove(),
        onActive: (active: boolean): void => { if (active !== this.groupEnabled()) this.change('enabled', '', active); },
        onExpand: (): void => { this.expanded = !this.expanded; } })
      if (this.expanded) {
        Column({ space: AppSpace.Xxs }) {
          Divider().strokeWidth(0.5).color(AppTheme.Divider)
          Text($r('app.string.matcha_installed', this.state.models.length, this.installedSize()))
            .fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
            .width('100%').padding({ top: AppSpace.Xxs, bottom: AppSpace.Xxs })
          ForEach(this.models(), (model: MatchaInstalledModel): void => {
            ModelManagementRow({ itemId: model.id, label: $r('app.string.matcha_model_name', model.name), grouped: true,
              blocked: this.blocked || this.state.busy, removable: true,
              showSwitch: true, switchEnabled: true, active: model.enabled,
              importLabel: $r('app.string.model_pack_replace'),
              onInfo: (): void => this.info(model),
              onImport: (): void => { this.change('import', model.id); },
              onActive: (active: boolean): void => { if (active !== model.enabled) this.change('enabled', model.id, active); },
              onRemove: (): void => this.confirmRemove(model) })
          }, (model: MatchaInstalledModel): string => model.id)
          if (this.state.result) {
            Text(this.state.result).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary).width('100%')
          }
          Button($r('app.string.tts_voice_management'), { type: ButtonType.Normal })
            .fontSize(AppFont.Body).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
            .width('100%').height(44).enabled(!this.state.busy && !this.blocked)
            .onClick((): void => { this.navStack.pushPathByName('voiceManagement', null); })
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: AppSpace.Sm, right: AppSpace.Sm, bottom: AppSpace.Xs })
      }
    }.width('100%').alignItems(HorizontalAlign.Start).borderRadius(AppRadius.Lg).backgroundColor(SecondaryPageTheme.surface())
  }
}
