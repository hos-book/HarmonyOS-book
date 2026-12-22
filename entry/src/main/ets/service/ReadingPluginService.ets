import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { ReadingPlugin, ReadingPluginPackage, JianjianPromptSet, RolePromptSet,
  JIANJIAN_PLUGIN, EBOOK_SPEECH_PLUGIN, ROLE_SPEECH_PLUGIN, SOURCE_RANKINGS_PLUGIN } from '../model/ReadingPlugin';
import { JianjianAiError, JianjianAiErrorCode } from '../model/JianjianAi';

export class ReadingPluginService {
  static readonly instance: ReadingPluginService = new ReadingPluginService();
  readonly sourceRankings: ReadingPlugin = new ReadingPlugin(SOURCE_RANKINGS_PLUGIN);
  readonly jianjian: ReadingPlugin = new ReadingPlugin(JIANJIAN_PLUGIN);
  readonly speech: ReadingPlugin = new ReadingPlugin(EBOOK_SPEECH_PLUGIN);
  readonly roles: ReadingPlugin = new ReadingPlugin(ROLE_SPEECH_PLUGIN);
  private store: preferences.Preferences | null = null;
  private initialization: Promise<void> | null = null;

  initialize(context: common.Context): Promise<void> {
    if (this.initialization === null) this.initialization = this.load(context);
    return this.initialization;
  }

  private async load(context: common.Context): Promise<void> {
    this.store = await preferences.getPreferences(context, { name: 'reading_plugins' });
    for (const plugin of [this.jianjian, this.speech, this.roles, this.sourceRankings]) {
      const raw = this.store.getSync(plugin.id, '');
      if (typeof raw === 'string' && raw) {
        plugin.pack = JSON.parse(raw);
        plugin.active = this.store.getSync(plugin.id + '.active', false) === true;
      }
    }
  }

  get assistantPrompts(): JianjianPromptSet {
    const prompts = this.jianjian.pack?.jianjian;
    if (!this.jianjian.active || !prompts) throw new JianjianAiError(JianjianAiErrorCode.CONFIG);
    return prompts;
  }

  get rolesEnabled(): boolean {
    return this.speech.active && this.roles.active;
  }

  get rolePrompts(): RolePromptSet {
    const prompts = this.roles.pack?.roles;
    if (!this.rolesEnabled || !prompts) throw new JianjianAiError(JianjianAiErrorCode.CONFIG);
    return prompts;
  }

  pluginFor(id: string): ReadingPlugin {
    if (id === SOURCE_RANKINGS_PLUGIN) return this.sourceRankings;
    if (id === EBOOK_SPEECH_PLUGIN) return this.speech;
    return id === JIANJIAN_PLUGIN ? this.jianjian : this.roles;
  }

  async install(pack: ReadingPluginPackage): Promise<void> {
    const plugin = this.pluginFor(pack.id);
    const abi = plugin === this.sourceRankings ? 'source-rankings-v1' :
      plugin === this.speech ? 'ebook-speech-v1' : 'reading-prompts-v1';
    const assistant = pack.jianjian;
    const roles = pack.roles;
    if (pack.format !== 1 || pack.abi !== abi || pack.id !== plugin.id || !(pack.version >= 1)) {
      throw new Error('reading_plugin_package');
    }
    const prompts: (string | undefined)[] = plugin === this.speech || plugin === this.sourceRankings ? [] : plugin === this.jianjian ?
      [assistant?.chat, assistant?.book, assistant?.chatEn, assistant?.bookEn, assistant?.evidence,
        assistant?.dictionary, assistant?.summary, assistant?.summaryPart, assistant?.summaryMerge,
        assistant?.summaryRules, assistant?.formatting] :
      [roles?.voiceRules, roles?.infer, roles?.reassign];
    if (prompts.some((value: string | undefined): boolean => typeof value !== 'string' || !value.trim())) {
      throw new Error('reading_plugin_prompts');
    }
    await this.store?.put(plugin.id, JSON.stringify(pack));
    await this.setActive(plugin, true);
    plugin.pack = pack;
  }

  async setActive(plugin: ReadingPlugin, active: boolean): Promise<void> {
    await this.store?.put(plugin.id + '.active', active);
    await this.store?.flush();
    plugin.active = active;
  }

  async remove(plugin: ReadingPlugin): Promise<void> {
    await this.setActive(plugin, false);
    await this.store?.delete(plugin.id);
    await this.store?.flush();
    plugin.pack = null;
  }
}
