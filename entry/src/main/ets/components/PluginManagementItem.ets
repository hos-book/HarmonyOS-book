import { ComicImagePlugin } from '../model/ComicImagePlugin';
import { MatchaInstalledModel, MatchaModelState } from '../model/MatchaTts';
import { ShengqiaoState } from '../model/ShengqiaoPlugin';
import { AiModelPackState } from '../model/AiModelPack';
import { AiModelPackService } from '../service/AiModelPackService';
import { MatchaModelService } from '../service/text/MatchaModelService';
import { ShengqiaoPluginService } from '../service/text/ShengqiaoPluginService';
import { PluginManager } from '../service/PluginManager';
import { PluginDefinition } from '../service/PluginRegistry';
import { MatchaModelCard } from './MatchaModelCard';
import { ShengqiaoPluginCard } from './ShengqiaoPluginCard';
import { ModelManagementRow } from './ModelManagementRow';
import { AppColor, AppFont, AppSpace, AppTheme } from '../theme/Theme';

@ComponentV2
export struct PluginManagementItem {
  @Require @Param entry: PluginDefinition;
  @Require @Param manager: PluginManager;
  @Require @Param navStack: NavPathStack;
  @Param blocked: boolean = false;
  @Param switching: boolean = false;
  @Event onImport: (part: string) => void = () => {};
  @Event onRemove: (part: string) => void = () => {};
  @Event onActive: (active: boolean, part: string) => void = () => {};
  @Local voices: MatchaModelState = MatchaModelService.instance.state;
  @Local bridge: ShengqiaoState = ShengqiaoPluginService.instance.state;
  @Local models: AiModelPackState = AiModelPackService.instance.state;

  private metadata(): Resource {
    if (this.entry.kind === 'bridge') {
      return $r('app.string.shengqiao_installed', this.bridge.version, this.bridge.voiceCount);
    }
    if (this.entry.kind === 'voices') {
      const bytes = this.voices.models.reduce((sum: number, model: MatchaInstalledModel): number => sum + model.bytes, 0);
      return $r('app.string.matcha_installed', this.voices.models.length, Math.round(bytes / 1048576));
    }
    if (this.entry.kind === 'model') {
      const id = this.entry.id;
      return $r('app.string.model_pack_size', Math.round(AiModelPackService.pack(id).bytes() / 1048576),
        Math.round(this.manager.usage(id).bytes / 1048576));
    }
    if (this.entry.kind === 'cleanup') return $r('app.string.plugin_cleanup_count', this.manager.comicParts().length);
    return $r('app.string.plugin_installed_version', this.manager.version(this.entry));
  }

  private summary(): ResourceStr {
    if (this.entry.kind === 'bridge') return $r('app.string.shengqiao_voice_count', this.bridge.voiceCount);
    if (this.entry.kind === 'voices') return $r('app.string.shengqiao_voice_count', this.voices.models.length);
    if (this.entry.kind === 'cleanup') return $r('app.string.plugin_cleanup_count', this.manager.comicParts().length);
    if (this.entry.kind === 'model') {
      return $r('app.string.model_storage_mib', Math.round(this.manager.usage(this.entry.id).bytes / 1048576));
    }
    return '';
  }

  private status(): ResourceStr {
    if (this.entry.kind === 'voices') {
      return this.voices.total > 0 ? $r('app.string.matcha_importing', this.voices.current, this.voices.total) : '';
    }
    return this.models.removing ? $r('app.string.model_pack_deleting') :
      this.models.verifying ? $r('app.string.model_pack_verifying') : $r('app.string.model_pack_importing', this.models.progress);
  }

  private remove(part: string = ''): void {
    let title = $r('app.string.model_pack_delete');
    let message = $r('app.string.model_pack_delete_hint');
    if (this.entry.kind === 'bridge') {
      title = $r('app.string.shengqiao_remove_title');
      message = $r('app.string.shengqiao_remove_hint');
    } else if (this.entry.kind === 'voices') {
      const voice = this.voices.models.find((model: MatchaInstalledModel): boolean => model.id === part);
      message = voice ? $r('app.string.matcha_remove_hint', voice.name) :
        $r('app.string.matcha_remove_all_hint', this.voices.models.length);
    } else if (this.entry.kind !== 'model') {
      this.onRemove(part);
      return;
    }
    this.getUIContext().showAlertDialog({ title, message,
      primaryButton: { value: $r('app.string.common_cancel'), action: (): void => {} },
      secondaryButton: { value: $r('app.string.comic_plugin_remove'), action: (): void => this.onRemove(part) } });
  }

  @LocalBuilder
  options(close: () => void) {
    if (this.entry.kind === 'voices') {
      MatchaModelCard({ blocked: this.blocked,
        onImport: (id: string): void => this.onImport(id),
        onRemove: (id: string): void => this.remove(id),
        onActive: (id: string, active: boolean): void => this.onActive(active, id),
        onManage: (): void => { close(); this.navStack.pushPathByName('voiceManagement', null); } })
    } else if (this.entry.kind === 'bridge') {
      ShengqiaoPluginCard({ blocked: this.blocked,
        onNavigate: (route: string): void => { close(); this.navStack.pushPathByName(route, null); } })
    } else if (this.entry.kind === 'cleanup') {
      ForEach(this.manager.comicParts(), (part: ComicImagePlugin): void => {
        Row({ space: AppSpace.Sm }) {
          Column({ space: AppSpace.Xxs }) {
            Text(part.id === 'comic-watermarks' ? $r('app.string.comic_plugin_watermarks') :
              $r('app.string.comic_plugin_banners')).fontSize(AppFont.BodyL).fontColor(AppTheme.TextPrimary)
            Text($r('app.string.comic_plugin_installed', part.version, Math.round(part.bytes / 1024)))
              .fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
            Text(part.id === 'comic-watermarks' ? $r('app.string.comic_plugin_watermarks_hint') :
              $r('app.string.comic_plugin_banners_hint')).fontSize(AppFont.Caption).fontColor(AppTheme.TextSecondary)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: part.active }).selectedColor(AppColor.Brand)
            .enabled(!this.blocked).width(36).height(22)
            .accessibilityText(part.id === 'comic-watermarks' ? $r('app.string.comic_plugin_watermarks') :
              $r('app.string.comic_plugin_banners'))
            .onChange((active: boolean): void => { if (active !== part.active) this.onActive(active, part.id); })
        }.width('100%').padding({ top: AppSpace.Xs, bottom: AppSpace.Xs })
      }, (part: ComicImagePlugin): string => part.id)
    }
  }

  build() {
    ModelManagementRow({ itemId: this.entry.id, label: this.entry.title, description: this.entry.description,
      extension: this.entry.dependency.length > 0, metadata: this.metadata(), summary: this.summary(),
      blocked: this.blocked || (this.entry.kind === 'bridge' && this.bridge.testing),
      switching: this.switching,
      showSwitch: this.entry.kind !== 'model', active: this.manager.active(this.entry), content: this.options,
      processing: this.models.busyId === this.entry.id || (this.entry.kind === 'voices' && this.voices.busy),
      cancellable: this.entry.kind === 'model' && !this.models.removing, status: this.status(),
      onCancel: (): void => AiModelPackService.instance.cancel(),
      importLabel: this.entry.kind === 'voices' ? $r('app.string.reading_plugin_import') : $r('app.string.comic_plugin_replace'),
      onImport: (): void => this.onImport(''), onRemove: (): void => this.remove(),
      onActive: (active: boolean): void => { if (active !== this.manager.active(this.entry)) this.onActive(active, ''); } })
  }
}
