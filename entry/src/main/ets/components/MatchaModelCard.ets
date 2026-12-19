import { MATCHA_MODEL_IDS, MatchaInstalledModel, MatchaModelState } from '../model/MatchaTts';
import { MatchaModelService } from '../service/text/MatchaModelService';
import { AppColor, AppFont, AppSpace, AppTheme } from '../theme/Theme';
import { ModelManagementRow } from './ModelManagementRow';

@ComponentV2
export struct MatchaModelCard {
  @Param blocked: boolean = false;
  @Local state: MatchaModelState = MatchaModelService.instance.state;
  @Event onImport: (id: string) => void = () => {};
  @Event onRemove: (id: string) => void = () => {};
  @Event onActive: (id: string, active: boolean) => void = () => {};
  @Event onManage: () => void = () => {};

  private models(): MatchaInstalledModel[] {
    return this.state.models.slice().sort((left: MatchaInstalledModel, right: MatchaInstalledModel): number =>
      MATCHA_MODEL_IDS.indexOf(left.id) - MATCHA_MODEL_IDS.indexOf(right.id));
  }

  build() {
    Column() {
      Divider().strokeWidth(0.5).color(AppTheme.Divider)
      ForEach(this.models(), (model: MatchaInstalledModel): void => {
        ModelManagementRow({ itemId: model.id, label: $r('app.string.matcha_model_name', model.name), inline: true,
          blocked: this.blocked || this.state.busy, showSwitch: true, active: model.enabled,
          importLabel: $r('app.string.model_pack_replace'),
          description: $r('app.string.matcha_model_info', model.name, Math.round(model.bytes / 1048576)),
          onImport: (): void => { this.onImport(model.id); },
          onActive: (active: boolean): void => { if (active !== model.enabled) this.onActive(model.id, active); },
          onRemove: (): void => this.onRemove(model.id) })
      }, (model: MatchaInstalledModel): string => model.id)
      if (this.state.result) {
        Text(this.state.result).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary).width('100%')
      }
      Button($r('app.string.tts_voice_management'), { type: ButtonType.Normal })
        .fontSize(AppFont.Body).fontColor(AppColor.Brand).backgroundColor(Color.Transparent)
        .width('100%').height(44).enabled(!this.state.busy && !this.blocked)
        .onClick((): void => { this.onManage(); })
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: AppSpace.Xs })
  }
}
