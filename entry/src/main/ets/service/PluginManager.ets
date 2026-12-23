import { common } from '@kit.AbilityKit';
import { emitter } from '@kit.BasicServicesKit';
import { AiModelPackUsage } from '../model/AiModelPack';
import { ComicImagePlugin, ComicImagePluginPackage } from '../model/ComicImagePlugin';
import { MatchaInstalledModel } from '../model/MatchaTts';
import { ReadingPlugin, ROLE_SPEECH_PLUGIN, SOURCE_RANKINGS_PLUGIN } from '../model/ReadingPlugin';
import { EVT_HOME_SOURCE_CHANGED } from './PreferenceService';
import { AiModelPackService } from './AiModelPackService';
import { ComicColorizationService } from './ComicColorizationService';
import { ComicImagePluginService } from './ComicImagePluginService';
import { PlaybackCoordinator } from './PlaybackCoordinator';
import { PluginPackage } from './PluginFilePicker';
import { OpenPluginService } from './OpenPluginService';
import { PluginDefinition, PluginGroup, COLOR_PLUGIN, SUBTITLE_PLUGIN } from './PluginRegistry';
import { ReadingPluginService } from './ReadingPluginService';
import { RankingPlugin } from './ranking/RankingPlugin';
import { RankingPreferences } from './ranking/RankingPreferences';
import { AudioSubtitleService } from './subtitle/AudioSubtitleService';
import { MatchaModelService } from './text/MatchaModelService';
import { MatchaTtsService } from './text/MatchaTtsService';
import { RoleSpeechService } from './text/RoleSpeechService';
import { ShengqiaoPluginService } from './text/ShengqiaoPluginService';
import { TextToSpeechService } from './text/TextToSpeechService';

/** 注册项共用管理入口，安装状态与运行配置由原业务服务持有。 */
@ObservedV2
export class PluginManager {
  private readonly reading: ReadingPluginService = ReadingPluginService.instance;
  private readonly comics: ComicImagePluginService = ComicImagePluginService.instance;
  private readonly voices: MatchaModelService = MatchaModelService.instance;
  private readonly bridge: ShengqiaoPluginService = ShengqiaoPluginService.instance;
  private readonly models: AiModelPackService = AiModelPackService.instance;
  @Trace private colorUsage: AiModelPackUsage = new AiModelPackUsage();
  @Trace private subtitleUsage: AiModelPackUsage = new AiModelPackUsage();
  @Trace private rankingVersion: number = 0;
  @Trace private rankingActive: boolean = false;
  private alive: boolean = false;

  async initialize(context: common.UIAbilityContext): Promise<void> {
    this.alive = true;
    await OpenPluginService.instance.initialize(context);
    await this.reading.initialize(context);
    await this.comics.initialize(context);
    await RankingPlugin.open(context.filesDir);
    this.refreshRanking();
    await this.voices.initialize(context);
    await this.bridge.initialize(context);
    await this.models.recover(context);
    this.refreshUsage(context);
  }

  close(): void {
    this.alive = false;
    this.models.cancel();
  }

  private refreshRanking(): void {
    this.rankingVersion = RankingPlugin.version();
    this.rankingActive = RankingPlugin.active;
  }

  private refreshUsage(context: common.Context): void {
    this.colorUsage = this.models.usage(context, COLOR_PLUGIN);
    this.subtitleUsage = this.models.usage(context, SUBTITLE_PLUGIN);
  }

  refreshStatus(context: common.Context): void {
    this.refreshRanking();
    this.refreshUsage(context);
  }

  private reader(id: string): ReadingPlugin {
    return this.reading.pluginFor(id);
  }

  usage(id: string): AiModelPackUsage {
    return id === COLOR_PLUGIN ? this.colorUsage : this.subtitleUsage;
  }

  comicParts(): ComicImagePlugin[] {
    return this.comics.state.plugins.filter((plugin: ComicImagePlugin): boolean => plugin.installed);
  }

  hasEntries(group: PluginGroup): boolean {
    return group.entries.some((entry: PluginDefinition): boolean => this.visible(entry));
  }

  visible(entry: PluginDefinition): boolean {
    switch (entry.kind) {
      case 'reading': return this.reader(entry.id).pack !== null;
      case 'open': return true;
      case 'ranking': return this.rankingVersion > 0;
      case 'bridge': return this.bridge.state.installed;
      case 'voices': return this.voices.state.models.length > 0 || this.voices.state.busy;
      case 'cleanup': return this.comicParts().length > 0;
      case 'model': return this.usage(entry.id).installed || this.models.isBusy(entry.id);
    }
  }

  removable(entry: PluginDefinition): boolean {
    if (!this.visible(entry)) return false;
    switch (entry.kind) {
      case 'voices': return !this.voices.state.busy && this.voices.state.models.length > 0;
      case 'bridge': return !this.bridge.state.testing && !this.bridge.state.busy;
      case 'model': return this.usage(entry.id).installed && !this.models.isBusy(entry.id);
      case 'cleanup': return !this.comics.state.busyId;
      default: return true;
    }
  }

  active(entry: PluginDefinition): boolean {
    switch (entry.kind) {
      case 'reading': return this.reader(entry.id).active;
      case 'open': return OpenPluginService.instance.packs.some((pack) => pack.id === entry.id && pack.active);
      case 'ranking': return this.rankingActive;
      case 'bridge': return this.bridge.state.active;
      case 'voices': return this.voices.state.models.some((model: MatchaInstalledModel): boolean => model.enabled);
      case 'cleanup': return this.comics.state.hasActive;
      case 'model': return this.usage(entry.id).installed;
    }
  }

  version(entry: PluginDefinition): string {
    switch (entry.kind) {
      case 'reading': return String(this.reader(entry.id).pack?.version ?? 0);
      case 'ranking': return String(this.rankingVersion);
      case 'bridge': return this.bridge.state.version;
      default: return '1';
    }
  }

  private async beforeModelChange(id: string): Promise<void> {
    if (id === COLOR_PLUGIN) await ComicColorizationService.pauseForModelChange();
    else await AudioSubtitleService.instance.pauseForModelChange();
  }

  private async changeModel(context: common.Context, id: string, uri?: string): Promise<void> {
    const before = (): Promise<void> => this.beforeModelChange(id);
    try {
      if (uri === undefined) await this.models.remove(context, id, before);
      else if (!await this.models.importFile(context, id, uri, (): boolean => this.alive, before)) {
        throw new Error('model_pack_cancelled');
      }
    } finally {
      this.refreshUsage(context);
      emitter.emit('app.ai.models.changed');
    }
  }

  private async prepareVoices(speech: TextToSpeechService): Promise<void> {
    PlaybackCoordinator.stopPreview?.();
    speech.pause();
    await MatchaTtsService.instance.release();
  }

  private async importVoices(context: common.UIAbilityContext, uris: string[], part: string): Promise<void> {
    const speech = TextToSpeechService.getInstance();
    await speech.initialize(context);
    const result = await this.voices.importFiles(context, (): Promise<void> => this.prepareVoices(speech), part, uris);
    if (result.imported.length > 0) await speech.refreshMatchaVoices(result.imported, true);
    if (result.failed > 0) throw new Error('matcha_import');
  }

  async install(context: common.UIAbilityContext, packs: PluginPackage[], part: string = ''): Promise<void> {
    const voiceFiles: string[] = [];
    for (const pack of packs) {
      const entry = pack.entry;
      if (entry.kind === 'open') await OpenPluginService.instance.install(pack.documents[0], pack.uri);
      else if (entry.kind === 'voices') voiceFiles.push(pack.uri);
      else if (entry.kind === 'model') await this.changeModel(context, entry.id, pack.uri);
      else if (entry.kind === 'reading') {
        await this.reading.install(JSON.parse(pack.documents[0]));
        if (entry.id === SOURCE_RANKINGS_PLUGIN) emitter.emit(EVT_HOME_SOURCE_CHANGED);
      } else if (entry.kind === 'ranking') {
        await RankingPreferences.changePlugin(context.filesDir, pack.documents[0]);
        this.refreshRanking();
        emitter.emit(EVT_HOME_SOURCE_CHANGED);
      } else if (entry.kind === 'bridge') {
        const speech = TextToSpeechService.getInstance();
        await speech.initialize(context);
        await this.bridge.install(JSON.parse(pack.documents[0]));
        await speech.refreshShengqiaoVoices(true);
      } else if (entry.kind === 'cleanup') {
        for (const raw of pack.documents) {
          const component: ComicImagePluginPackage = JSON.parse(raw);
          await this.comics.install(component.id, component);
        }
      }
    }
    if (voiceFiles.length > 0) await this.importVoices(context, voiceFiles, part);
  }

  async setActive(context: common.UIAbilityContext, entry: PluginDefinition, active: boolean,
    part: string = ''): Promise<void> {
    await this.change(context, entry, part, active);
  }

  async remove(context: common.UIAbilityContext, entry: PluginDefinition, part: string = ''): Promise<void> {
    await this.change(context, entry, part);
  }

  private async change(context: common.UIAbilityContext, entry: PluginDefinition, part: string,
    active?: boolean): Promise<void> {
    if (entry.kind === 'reading') {
      await this.changeReading(this.reader(entry.id), active);
      if (entry.id === SOURCE_RANKINGS_PLUGIN) emitter.emit(EVT_HOME_SOURCE_CHANGED);
    } else if (entry.kind === 'ranking') {
      if (active === undefined) await RankingPreferences.changePlugin(context.filesDir);
      else await RankingPreferences.setPluginActive(active);
      this.refreshRanking();
      emitter.emit(EVT_HOME_SOURCE_CHANGED);
    } else if (entry.kind === 'cleanup') {
      for (const plugin of this.comicParts()) {
        if (part && plugin.id !== part) continue;
        if (active === undefined) await this.comics.remove(plugin.id);
        else await this.comics.setActive(plugin.id, active);
      }
    } else if (entry.kind === 'bridge') {
      const speech = TextToSpeechService.getInstance();
      await speech.initialize(context);
      if (active === undefined) await this.bridge.remove();
      else await this.bridge.setActive(active);
      await speech.refreshShengqiaoVoices(false);
    } else if (entry.kind === 'voices') {
      const speech = TextToSpeechService.getInstance();
      await speech.initialize(context);
      await this.prepareVoices(speech);
      if (active === undefined) await this.voices.remove(part);
      else await this.voices.setEnabled(part, active);
      const enabled = active ? this.voices.state.models.filter((model: MatchaInstalledModel): boolean =>
        !part || model.id === part).map((model: MatchaInstalledModel): string => model.id) : [];
      await speech.refreshMatchaVoices(enabled);
    } else if (entry.kind === 'model' && active === undefined) {
      await this.changeModel(context, entry.id);
    }
  }

  private async changeReading(plugin: ReadingPlugin, active?: boolean): Promise<void> {
    const changingRoles = plugin.id === ROLE_SPEECH_PLUGIN && plugin.active !== (active === true);
    if (active === undefined) await this.reading.remove(plugin);
    else await this.reading.setActive(plugin, active);
    if (plugin === this.reading.speech && !plugin.active) {
      RoleSpeechService.getInstance().cancel();
      const speech = TextToSpeechService.getInstance();
      if (speech.state.selected || speech.state.active) speech.stop(false, true);
    } else if (changingRoles) {
      RoleSpeechService.getInstance().cancel();
      const speech = TextToSpeechService.getInstance();
      if (speech.state.active) await speech.refreshRoleSpeech(speech.state.playing || speech.state.loading);
    }
  }
}
