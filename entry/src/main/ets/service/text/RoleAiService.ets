import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { CustomTtsConfig } from '../../model/CustomTtsConfig';
import { JianjianAiConfig, JianjianAiError, JianjianAiErrorCode, JianjianAiMessage } from '../../model/JianjianAi';
import { RoleAiState, RoleInferenceRequest, RoleModelAnswer, RoleSpeaker,
  RoleVoiceMatch, RoleVoiceOption, RoleVoiceRequest } from '../../model/RoleSpeech';
import { JianjianAiService } from '../JianjianAiService';
import { ReadingPluginService } from '../ReadingPluginService';
import { RoleVoiceMetadata } from './RoleVoiceMetadata';
import { RoleVoiceMatcher } from './RoleVoiceMatcher';

/** 复用已有 AI 配置，根据人物上下文与音色资料安排角色声音。 */
export class RoleAiService {
  static readonly instance: RoleAiService = new RoleAiService();
  readonly state: RoleAiState = new RoleAiState();
  private store: preferences.Preferences | null = null;
  private context: common.Context | null = null;
  private config: JianjianAiConfig = new JianjianAiConfig();
  private client: JianjianAiService = new JianjianAiService();

  async initialize(context: common.Context): Promise<void> {
    await ReadingPluginService.instance.initialize(context);
    if (!ReadingPluginService.instance.roles.active) return;
    this.context = context;
    if (this.store === null) {
      this.store = await preferences.getPreferences(context, { name: 'role_speech_model' });
      this.state.enabled = this.store.getSync('enabled', false) === true;
    }
    this.config = await JianjianAiService.loadConfig(context);
    this.state.configured = this.config.address.length > 0 && this.config.apiKey.length > 0 && this.config.model.length > 0;
    this.state.model = this.config.model;
  }

  async setEnabled(enabled: boolean): Promise<void> {
    if (this.store === null) return;
    if (enabled) JianjianAiService.normalize(this.config, true);
    await this.store.put('enabled', enabled);
    await this.store.flush();
    this.state.enabled = enabled;
    if (!enabled) this.cancel();
  }

  cancel(): void { this.client.cancel(); }

  private async chat(client: JianjianAiService, messages: JianjianAiMessage[], prompt: string): Promise<string> {
    const context = this.context;
    if (context === null) throw new JianjianAiError(JianjianAiErrorCode.CONFIG);
    return client.chat(context, messages, prompt, (config: JianjianAiConfig): void => {
      this.config = config;
      this.state.model = config.model;
    }, true);
  }

  static voiceOptions(configs: CustomTtsConfig[], selected: string): RoleVoiceOption[] {
    return configs.filter((item: CustomTtsConfig): boolean => item.enabled).map((item: CustomTtsConfig): RoleVoiceOption => {
      const voice = new RoleVoiceOption();
      voice.id = item.id;
      voice.description = item.group ? `${item.name}；${item.group}` : item.name;
      const traits = RoleVoiceMetadata.traits(item);
      if (item.voiceTraitsSource === 'manual') {
        voice.gender = RoleVoiceMetadata.gender(item.voiceGender); voice.ages = item.voiceAges.slice();
        if (item.voiceDescription) voice.description += '；' + item.voiceDescription;
      } else if (traits) {
        voice.gender = traits.gender; voice.ages = RoleVoiceMetadata.voiceAges(traits.age);
        if (traits.description) voice.description += '；' + traits.description;
      }
      voice.preferred = item.id !== selected;
      return voice;
    });
  }

  static gender(value: string | undefined): string {
    return RoleVoiceMetadata.gender(value);
  }

  private static voicePayload(voices: RoleVoiceOption[], known: RoleSpeaker[], roleId: string = ''):
    [string, string, string, string[], number, boolean][] {
    return voices.map((voice: RoleVoiceOption): [string, string, string, string[], number, boolean] => {
      const usedCount = known.filter((speaker: RoleSpeaker): boolean =>
        speaker.id !== roleId && speaker.voiceId === voice.id).length;
      return [voice.id, voice.description, voice.gender, voice.ages, usedCount, voice.preferred && usedCount === 0];
    });
  }

  static voiceMatch(answer: RoleVoiceMatch, voices: RoleVoiceOption[]): RoleVoiceMatch {
    if (answer === null || typeof answer.profile !== 'string' || typeof answer.voiceId !== 'string') {
      throw new JianjianAiError(JianjianAiErrorCode.INVALID);
    }
    const match = new RoleVoiceMatch();
    match.profile = answer.profile.trim(); match.voiceId = answer.voiceId.trim();
    match.gender = RoleAiService.gender(answer.gender);
    match.age = RoleVoiceMetadata.age(answer.age);
    if (match.voiceId && !voices.some((voice: RoleVoiceOption): boolean => voice.id === match.voiceId)) {
      throw new JianjianAiError(JianjianAiErrorCode.INVALID);
    }
    return match;
  }

  async infer(request: RoleInferenceRequest, known: RoleSpeaker[], voices: RoleVoiceOption[],
    client: JianjianAiService = this.client): Promise<RoleModelAnswer[]> {
    const prompts = ReadingPluginService.instance.rolePrompts;
    const prompt = prompts.infer.replace('{voiceRules}', prompts.voiceRules);
    const payload = new RoleAiPayload();
    payload.context = request.context;
    payload.lines = request.lines;
    payload.known = known;
    payload.voices = RoleAiService.voicePayload(voices, known);
    const reply = await this.chat(client, [new JianjianAiMessage('user', JSON.stringify(payload))], prompt);
    try {
      const answers: RoleModelAnswer[] = JSON.parse(reply);
      if (!Array.isArray(answers)) throw new Error('role_ai_response');
      return answers;
    } catch (_error) { throw new JianjianAiError(JianjianAiErrorCode.INVALID); }
  }

  async reassign(request: RoleVoiceRequest, client: JianjianAiService): Promise<RoleVoiceMatch> {
    const prompts = ReadingPluginService.instance.rolePrompts;
    const prompt = prompts.reassign.replace('{voiceRules}', prompts.voiceRules);
    const payload = new RoleVoicePayload();
    payload.speaker = request.speaker; payload.context = request.context; payload.known = request.known;
    payload.voices = RoleAiService.voicePayload(request.voices, request.known, request.speaker.id);
    const reply = await this.chat(client, [new JianjianAiMessage('user', JSON.stringify(payload))], prompt);
    try {
      const answer: RoleVoiceMatch = JSON.parse(reply);
      const match = RoleAiService.voiceMatch(answer, request.voices);
      if (request.speaker.genderSource === 'manual' || match.gender === 'pending') {
        match.gender = RoleAiService.gender(request.speaker.gender);
      }
      if (request.speaker.ageSource === 'manual' || match.age === 'pending') {
        match.age = RoleVoiceMetadata.age(request.speaker.age);
      }
      match.voiceId = RoleVoiceMatcher.choose(match.voiceId, request.voices, match.gender, match.age,
        request.known, request.speaker.id);
      return match;
    } catch (_error) { throw new JianjianAiError(JianjianAiErrorCode.INVALID); }
  }
}

class RoleAiPayload extends RoleInferenceRequest {
  known: RoleSpeaker[] = [];
  voices: [string, string, string, string[], number, boolean][] = [];
}

class RoleVoicePayload {
  speaker: RoleSpeaker = new RoleSpeaker();
  context: string = '';
  known: RoleSpeaker[] = [];
  voices: [string, string, string, string[], number, boolean][] = [];
}
