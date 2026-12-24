import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo, fileUri, picker } from '@kit.CoreFileKit';
import { MATCHA_MODEL_IDS } from '../model/MatchaTts';
import { EpubArchive } from './text/EpubArchive';
import { FileOpenRouting } from '../utils/FileOpenRouting';
import { PluginDefinition, PluginGroup, PluginManifest, PluginRegistry, MATCHA_PLUGIN, COLOR_PLUGIN, SUBTITLE_PLUGIN } from './PluginRegistry';
import { transformText } from 'libhsda_core.so';

const LEGACY_EBOOK_SPEECH_PLUGIN: string = 'ebook-speech';

export class PluginPackage {
  readonly entry: PluginDefinition;
  readonly uri: string;
  readonly documents: string[];

  constructor(entry: PluginDefinition, uri: string, documents: string[] = []) {
    this.entry = entry;
    this.uri = uri;
    this.documents = documents;
  }
}

export class PluginImportItem {
  uri: string;
  path: string;
  size: number;
  pack?: PluginPackage;

  constructor(uri: string, path: string, size: number, pack?: PluginPackage) {
    this.uri = uri;
    this.path = path;
    this.size = size;
    this.pack = pack;
  }

  async importWith(cacheDir: string, install: (pack: PluginPackage) => Promise<void>): Promise<boolean> {
    if (this.pack) {
      await install(this.pack);
      return true;
    }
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
      const pack = await PluginFilePicker.identify(uri);
      if (pack === null) return false;
      if (!pack) throw new Error('plugin_package');
      await install(pack);
      return true;
    } finally { await fileIo.unlink(target); }
  }
}

export class PluginFilePicker {
  static async pick(context: common.UIAbilityContext, expected?: PluginDefinition, part: string = ''): Promise<string[]> {
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = !expected ? PluginRegistry.groups.reduce((count: number, group: PluginGroup): number =>
      count + group.entries.length, 0) : expected.kind === 'voices' && !part ? MATCHA_MODEL_IDS.length : 1;
    const suffixes = !expected ? '.jtplugin,.qyplugin,.jtmodel,.zip' : expected.id === COLOR_PLUGIN ?
      '.jtplugin,.jtmodel' : expected.archiveResource ? '.jtplugin,.zip' : '.jtplugin';
    options.fileSuffixFilters = [context.resourceManager.getStringSync($r('app.string.reading_plugin_import').id) + '|' + suffixes];
    return new picker.DocumentViewPicker(context).select(options);
  }

  private static async legacyDocument(uri: string): Promise<boolean> {
    const source = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const header = new ArrayBuffer(2);
      await fileIo.read(source.fd, header);
      const bytes = new Uint8Array(header);
      return bytes[0] !== 0x50 || bytes[1] !== 0x4b;
    } finally { await fileIo.close(source); }
  }

  private static async readText(archive: EpubArchive, path: string): Promise<string> {
    return util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(new Uint8Array(await archive.read(path)));
  }

  private static openPack(uri: string, manifest: PluginManifest): PluginPackage {
    const title = $r('app.string.jtp_title');
    return new PluginPackage(new PluginDefinition(manifest.id, 'open', title, title), uri, [JSON.stringify(manifest)]);
  }

  private static async fromManifest(uri: string, archive: EpubArchive): Promise<PluginPackage | null> {
    const manifest: PluginManifest = JSON.parse(await PluginFilePicker.readText(archive, 'manifest.json'));
    if (manifest.format === 3) {
      manifest.script = await PluginFilePicker.readText(archive, 'main.js');
      return PluginFilePicker.openPack(uri, manifest);
    }
    if (manifest.format === 2 && manifest.id === LEGACY_EBOOK_SPEECH_PLUGIN) return null;
    const entry = PluginRegistry.resolve(manifest.id);
    if (manifest.format !== 2 || entry.id !== manifest.id) throw new Error('plugin_package');
    // 模型与音色直接复用包内原始目录，交给对应的业务服务读取。
    if (entry.archiveResource) return new PluginPackage(entry, uri);
    const documents: string[] = [];
    const ids = entry.parts.length > 0 ? entry.parts : [entry.id];
    for (const id of ids) {
      const path = `resources/${id}.json`;
      if (!manifest.resources.includes(path)) throw new Error('plugin_package');
      const raw = await PluginFilePicker.readText(archive, path);
      const payload: PluginManifest = JSON.parse(raw);
      if (payload.id !== id) throw new Error('plugin_id');
      documents.push(raw);
    }
    return new PluginPackage(entry, uri, documents);
  }

  static async identify(uri: string, items?: PluginImportItem[], fileType: string = ''): Promise<PluginPackage | null | undefined> {
    const ext = FileOpenRouting.extension(uri, fileType);
    if (ext === '.jtmodel') return new PluginPackage(PluginRegistry.resolve(COLOR_PLUGIN), uri);
    if ((ext === '.jtplugin' || ext === '.download') && await PluginFilePicker.legacyDocument(uri)) {
      const raw = await PluginFilePicker.readPlugin(uri);
      const header: PluginManifest = JSON.parse(raw);
      if (header.format === 3) return PluginFilePicker.openPack(uri, header);
      if (header.format === 1 && header.id === LEGACY_EBOOK_SPEECH_PLUGIN) return null;
      const entry = PluginRegistry.resolve(header.id);
      if (entry.archiveResource) throw new Error('plugin_package');
      return new PluginPackage(entry, uri, [raw]);
    }
    const archive = await EpubArchive.open(uri);
    try {
      if (ext === '.qyplugin') return await PluginFilePicker.readQingyePack(uri, archive);
      if (ext === '.jtplugin') return await PluginFilePicker.fromManifest(uri, archive);
      if (ext === '.download') {
        const path = PluginFilePicker.qingyeManifestCandidate(archive);
        if (path) {
          const raw = await PluginFilePicker.readText(archive, path);
          const header: Record<string, Object> = JSON.parse(raw);
          if (header['format'] === 'qyplugin') return PluginFilePicker.qingyePack(uri, raw);
          if (path === 'manifest.json' && (header['format'] === 2 || header['format'] === 3)) {
            return await PluginFilePicker.fromManifest(uri, archive);
          }
        }
      }
      if (archive.has('model-pack.json')) return new PluginPackage(PluginRegistry.resolve(SUBTITLE_PLUGIN), uri);
      if (MATCHA_MODEL_IDS.some((id: string): boolean => archive.has(`${id}/tts.json`))) {
        return new PluginPackage(PluginRegistry.resolve(MATCHA_PLUGIN), uri);
      }
      if (items) {
        const paths = archive.paths().filter((path: string): boolean => /\.(jtplugin|qyplugin|jtmodel|zip)$/i.test(path));
        for (const path of paths) items.push(new PluginImportItem(uri, path, archive.resourceSize(path)));
        if (paths.length > 0) return undefined;
      }
      throw new Error('model_pack_invalid');
    } finally { await archive.close(); }
  }

  private static async readQingyePack(uri: string, archive: EpubArchive): Promise<PluginPackage> {
    const raw = await PluginFilePicker.readText(archive, PluginFilePicker.qingyeManifestPath(archive));
    return PluginFilePicker.qingyePack(uri, raw);
  }

  private static qingyePack(uri: string, raw: string): PluginPackage {
    const normalized: PluginManifest = JSON.parse(transformText(raw, 15));
    const title = $r('app.string.jtp_title');
    return new PluginPackage(new PluginDefinition(normalized.id, 'open', title, title), uri, [raw]);
  }

  private static qingyeManifestCandidate(archive: EpubArchive): string {
    if (archive.has('manifest.json')) return 'manifest.json';
    const paths = archive.paths().filter((path: string): boolean => /^[^/]+\/manifest\.json$/.test(path));
    return paths.length === 1 ? paths[0] : '';
  }

  static qingyeManifestPath(archive: EpubArchive): string {
    const path = PluginFilePicker.qingyeManifestCandidate(archive);
    if (!path) throw new Error('plugin_package');
    return path;
  }

  static async selected(pack: PluginPackage): Promise<PluginImportItem> {
    const source = await fileIo.open(pack.uri, fileIo.OpenMode.READ_ONLY);
    try {
      return new PluginImportItem(pack.uri, new fileUri.FileUri(pack.uri).name, (await fileIo.stat(source.fd)).size, pack);
    } finally { await fileIo.close(source); }
  }

  private static async readPlugin(uri: string): Promise<string> {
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
