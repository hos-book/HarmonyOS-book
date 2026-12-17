import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo, fileUri, picker } from '@kit.CoreFileKit';
import { MATCHA_MODEL_IDS } from '../model/MatchaTts';
import { EpubArchive } from './text/EpubArchive';

export class PluginImportItem {
  uri: string;
  path: string;
  size: number;
  type: string;

  constructor(uri: string, path: string, size: number, type: string = '') {
    this.uri = uri;
    this.path = path;
    this.size = size;
    this.type = type;
  }

  async importWith(cacheDir: string, install: (type: string, uri: string) => Promise<void>): Promise<void> {
    if (this.type) return install(this.type, this.uri);
    const suffix = this.path.substring(this.path.lastIndexOf('.')).toLowerCase();
    const target = `${cacheDir}/plugin_import_${Date.now()}${suffix}`;
    const output = await fileIo.open(target, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
    try {
      try {
        const archive = await EpubArchive.open(this.uri);
        try { await archive.extract(this.path, output.fd); }
        finally { await archive.close(); }
      } finally { await fileIo.close(output); }
      const uri = fileUri.getUriFromPath(target);
      await install(await PluginFilePicker.identify(uri), uri);
    } finally { await fileIo.unlink(target); }
  }
}

export class PluginFilePicker {
  static async pick(context: common.UIAbilityContext, pluginOnly: boolean): Promise<string[]> {
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = pluginOnly ? 1 : MATCHA_MODEL_IDS.length;
    const suffixes = pluginOnly ? '.jtplugin' : '.jtplugin,.jtmodel,.zip';
    options.fileSuffixFilters = [context.resourceManager.getStringSync($r('app.string.reading_plugin_import').id) + '|' + suffixes];
    return new picker.DocumentViewPicker(context).select(options);
  }

  static async identify(uri: string, items?: PluginImportItem[]): Promise<string> {
    const name = new fileUri.FileUri(uri).name.toLowerCase();
    if (name.endsWith('.jtplugin')) return 'plugin';
    if (name.endsWith('.jtmodel')) return 'comic-color-v1';
    const archive = await EpubArchive.open(uri);
    try {
      if (archive.has('model-pack.json')) return 'audio-subtitle-v1';
      if (MATCHA_MODEL_IDS.some((id: string): boolean => archive.has(`${id}/tts.json`))) return 'matcha';
      if (items) {
        const paths = archive.paths().filter((path: string): boolean => /\.(jtplugin|jtmodel|zip)$/i.test(path));
        for (const path of paths) items.push(new PluginImportItem(uri, path, archive.resourceSize(path)));
        if (paths.length > 0) return 'bundle';
      }
      throw new Error('model_pack_invalid');
    } finally { await archive.close(); }
  }

  static async selected(uri: string, type: string): Promise<PluginImportItem> {
    const source = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try { return new PluginImportItem(uri, new fileUri.FileUri(uri).name, (await fileIo.stat(source.fd)).size, type); }
    finally { await fileIo.close(source); }
  }

  static async readPlugin(uri: string): Promise<string> {
    const source = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const bytes = new ArrayBuffer((await fileIo.stat(source.fd)).size);
      let offset = 0;
      while (offset < bytes.byteLength) {
        const part = new ArrayBuffer(bytes.byteLength - offset);
        const read = await fileIo.read(source.fd, part);
        if (read === 0) throw new Error('plugin_package');
        new Uint8Array(bytes).set(new Uint8Array(part, 0, read), offset);
        offset += read;
      }
      return util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(new Uint8Array(bytes));
    } finally { await fileIo.close(source); }
  }
}
