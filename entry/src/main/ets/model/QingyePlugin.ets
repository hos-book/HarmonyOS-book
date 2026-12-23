export class QingyePanel {
  id: string = '';
  title: string = '';
  path: string = '';
  handler: string = '';
  kind: string = '';
}

export class QingyeSettingOption {
  label: string = '';
  value: string = '';
}

export class QingyeSetting {
  key: string = '';
  label: string = '';
  type: string = '';
  description: string = '';
  placeholder: string = '';
  default?: Object;
  options?: QingyeSettingOption[];
  min?: number;
  max?: number;
  step?: number;
  unit?: string;
  toggleable?: boolean;
}

export class QingyeAction {
  id: string = '';
  label: string = '';
  handler: string = '';
}

export class QingyeSource {
  id?: string;
  name: string = '';
  group?: string;
  mediaType: string = 'text';
  hasExplore: boolean = false;
  handlers: Record<string, string> = {};
}

export class QingyeManifest {
  runtime: string = '';
  main: string = '';
  permissions: string[] = [];
  domains: string[] = [];
  panels: QingyePanel[] = [];
  settings?: QingyeSetting[];
  actions?: QingyeAction[];
  sources: QingyeSource[] = [];
  contributes: Record<string, Object> = {};
  prefix: string = '';
  archive: string = '';
  modules: string = '';
}

export class QingyePanelRoute {
  id: string = '';
  panel: string = '';
  title: string = '';
  handler: string = '';
  input: string = '{}';
  bookContext: string = '';
  invalidateContent?: (index: number) => Promise<boolean>;
}

export class QingyeReaderContext {
  bookUrl: string = '';
  bookName: string = '';
  name: string = '';
  origin: string = '';
  author: string = '';
  chapterIndex: number = 0;
  chapterTitle: string = '';
  sourceUrl: string = '';
  chapterUrl: string = '';
  text: string = '';
  content: string = '';
  event?: string;
  timestamp?: number;
}

export class QingyeReaderEvents {
  events: string[] = [];
  handler: string = '';
}

export class QingyeReaderAction {
  id: string = '';
  title: string = '';
  placement: string = '';
  bookTypes?: string[];
  panel?: string;
  handler: string = '';
  pluginId: string = '';
}

export class QingyeProcessor {
  handler: string = '';
  order: number = 100;
}

export class QingyeInteraction {
  panel: string = '';
  panelHandler: string = '';
  title: string = '';
}
