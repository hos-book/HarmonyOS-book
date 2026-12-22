import { EBOOK_SPEECH_PLUGIN, JIANJIAN_PLUGIN, ROLE_SPEECH_PLUGIN } from '../model/ReadingPlugin';
import { RANKING_PLUGIN } from './ranking/RankingPlugin';
import { SOURCE_RANKINGS_PLUGIN } from '../model/ReadingPlugin';

export const MATCHA_PLUGIN: string = 'matcha';
export const BRIDGE_PLUGIN: string = 'shengqiao';
export const CLEANUP_PLUGIN: string = 'comic-cleanup';
export const SUBTITLE_PLUGIN: string = 'audio-subtitle-v1';
export const COLOR_PLUGIN: string = 'comic-color-v1';

export type PluginKind = 'reading' | 'ranking' | 'bridge' | 'voices' | 'cleanup' | 'model' | 'open';

export class PluginManifest {
  script: string = '';
  format: number = 0;
  id: string = '';
  name: string = '';
  version: string = '';
  group: string = '';
  dependencies: string[] = [];
  resources: string[] = [];
}

export class PluginDefinition {
  readonly id: string;
  readonly kind: PluginKind;
  readonly title: Resource;
  readonly description: Resource;
  readonly dependency: string;
  readonly parts: string[];

  constructor(id: string, kind: PluginKind, title: Resource, description: Resource,
    dependency: string = '', parts: string[] = []) {
    this.id = id;
    this.kind = kind;
    this.title = title;
    this.description = description;
    this.dependency = dependency;
    this.parts = parts;
  }

  get archiveResource(): boolean { return this.kind === 'model' || this.kind === 'voices'; }
}

export class PluginGroup {
  readonly id: string;
  readonly title: Resource;
  readonly entries: PluginDefinition[];

  constructor(id: string, title: Resource, entries: PluginDefinition[]) {
    this.id = id;
    this.title = title;
    this.entries = entries;
  }
}

export class PluginRegistry {
  static readonly groups: PluginGroup[] = [
    new PluginGroup('reading', $r('app.string.model_group_reading'), [
      new PluginDefinition(JIANJIAN_PLUGIN, 'reading', $r('app.string.reading_plugin_assistant'),
        $r('app.string.reading_plugin_assistant_hint'))
    ]),
    new PluginGroup('audio', $r('app.string.model_group_audio'), [
      new PluginDefinition(EBOOK_SPEECH_PLUGIN, 'reading', $r('app.string.reading_plugin_speech'),
        $r('app.string.reading_plugin_speech_hint')),
      new PluginDefinition(ROLE_SPEECH_PLUGIN, 'reading', $r('app.string.role_speech_title'),
        $r('app.string.reading_plugin_roles_hint'), EBOOK_SPEECH_PLUGIN),
      new PluginDefinition(MATCHA_PLUGIN, 'voices', $r('app.string.matcha_title'),
        $r('app.string.matcha_description'), EBOOK_SPEECH_PLUGIN),
      new PluginDefinition(BRIDGE_PLUGIN, 'bridge', $r('app.string.shengqiao_title'),
        $r('app.string.shengqiao_description'), EBOOK_SPEECH_PLUGIN),
      new PluginDefinition(SUBTITLE_PLUGIN, 'model', $r('app.string.model_pack_subtitle'),
        $r('app.string.model_pack_subtitle_hint'))
    ]),
    new PluginGroup('comics', $r('app.string.model_group_comics'), [
      new PluginDefinition(CLEANUP_PLUGIN, 'cleanup', $r('app.string.plugin_cleanup_title'),
        $r('app.string.plugin_cleanup_description'), '', ['comic-watermarks', 'edge-banners']),
      new PluginDefinition(COLOR_PLUGIN, 'model', $r('app.string.model_pack_color'),
        $r('app.string.model_pack_color_hint'))
    ]),
    new PluginGroup('discovery', $r('app.string.model_group_discovery'), [
      new PluginDefinition(SOURCE_RANKINGS_PLUGIN, 'reading', $r('app.string.source_rankings_title'),
        $r('app.string.source_rankings_hint')),
      new PluginDefinition(RANKING_PLUGIN, 'ranking', $r('app.string.ranking_plugin_title'),
        $r('app.string.ranking_plugin_hint'))
    ])
  ];

  static resolve(id: string): PluginDefinition {
    for (const group of PluginRegistry.groups) {
      for (const entry of group.entries) {
        if (entry.id === id || entry.parts.includes(id)) return entry;
      }
    }
    throw new Error('plugin_id');
  }
}
