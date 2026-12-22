export const SOURCE_RANKINGS_PLUGIN: string = 'source-rankings';
export const JIANJIAN_PLUGIN: string = 'jianjian';
export const EBOOK_SPEECH_PLUGIN: string = 'ebook-speech';
export const ROLE_SPEECH_PLUGIN: string = 'role-speech';

export class JianjianPromptSet {
  chat: string = '';
  book: string = '';
  chatEn: string = '';
  bookEn: string = '';
  evidence: string = '';
  dictionary: string = '';
  summary: string = '';
  summaryPart: string = '';
  summaryMerge: string = '';
  summaryRules: string = '';
  formatting: string = '';
}

export class RolePromptSet {
  voiceRules: string = '';
  infer: string = '';
  reassign: string = '';
}

export class ReadingPluginPackage {
  format: number = 1;
  id: string = '';
  abi: string = '';
  version: number = 0;
  channels?: string[];
  jianjian?: JianjianPromptSet;
  roles?: RolePromptSet;
}

@ObservedV2
export class ReadingPlugin {
  readonly id: string;
  @Trace active: boolean = false;
  @Trace pack: ReadingPluginPackage | null = null;

  constructor(id: string) { this.id = id; }
}
