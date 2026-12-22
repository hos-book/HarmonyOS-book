import { Want } from '@kit.AbilityKit';
import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';
import { PreferenceService } from '../service/PreferenceService';
import { SHELF_CARD, ShelfWidgetService } from '../service/ShelfWidgetService';

export default class ShelfFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const id = want.parameters?.[formInfo.FormParam.IDENTITY_KEY];
    if (typeof id === 'string') {
      ShelfWidgetService.refresh(this.context, id, want.parameters?.[formInfo.FormParam.TEMPORARY_KEY] !== true);
    }
    return formBindingData.createFormBindingData('{}');
  }

  onUpdateForm(id: string): void { ShelfWidgetService.refresh(this.context, id, true); }

  onCastToNormalForm(id: string): void { this.onUpdateForm(id); }

  async onRemoveForm(id: string): Promise<void> {
    await PreferenceService.init(this.context);
    await PreferenceService.removeWidgetFormId(SHELF_CARD, id);
  }
}
