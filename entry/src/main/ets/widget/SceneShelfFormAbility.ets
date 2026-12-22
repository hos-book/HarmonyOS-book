import { Want } from '@kit.AbilityKit';
import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';
import { PreferenceService } from '../service/PreferenceService';
import { SCENE_SHELF_CARD, SceneShelfWidgetService } from '../service/SceneShelfWidgetService';

export default class SceneShelfFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const id = want.parameters?.[formInfo.FormParam.IDENTITY_KEY];
    if (typeof id === 'string') {
      SceneShelfWidgetService.refresh(this.context, id,
        want.parameters?.[formInfo.FormParam.TEMPORARY_KEY] !== true);
    }
    return formBindingData.createFormBindingData('{}');
  }

  onUpdateForm(id: string): void { SceneShelfWidgetService.refresh(this.context, id, true); }

  onCastToNormalForm(id: string): void { this.onUpdateForm(id); }

  async onRemoveForm(id: string): Promise<void> {
    await PreferenceService.init(this.context);
    await PreferenceService.removeWidgetFormId(SCENE_SHELF_CARD, id);
  }
}
