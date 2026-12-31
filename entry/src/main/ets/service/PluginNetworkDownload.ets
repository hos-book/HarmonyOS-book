import { common } from '@kit.AbilityKit';
import { request } from '@kit.BasicServicesKit';

export class PluginNetworkDownload {
  private cancelled: boolean = false;
  private rejectDownload?: (error: Error) => void;

  static fileName(address: string): string {
    const path = address.split(/[?#]/)[0].toLowerCase();
    const suffix = ['.qyplugin', '.jtplugin', '.jtmodel', '.zip'].find((ext: string): boolean => path.endsWith(ext));
    return `plugin_network_${Date.now()}${suffix ?? '.download'}`;
  }

  cancel(): void {
    this.cancelled = true;
    this.rejectDownload?.(new Error('plugin_download_cancelled'));
  }

  async download(context: common.UIAbilityContext, address: string, name: string,
    progress: (received: number, total: number) => void): Promise<void> {
    this.cancelled = false;
    const task = await request.agent.create(context, {
      action: request.agent.Action.DOWNLOAD,
      mode: request.agent.Mode.FOREGROUND,
      url: address,
      saveas: `internal://cache/${name}`,
      headers: {
        'User-Agent': 'Mozilla/5.0 (HarmonyOS; ArkWeb) AppleWebKit/537.36 Chrome/114 Safari/537.36',
        'Accept': '*/*'
      },
      metered: true
    });
    try {
      if (this.cancelled) throw new Error('plugin_download_cancelled');
      await new Promise<void>((resolve, reject) => {
        this.rejectDownload = reject;
        task.on('progress', (info: request.agent.Progress): void => progress(info.processed, info.sizes[0]));
        task.on('completed', (): void => resolve());
        task.on('failed', (): void => reject(new Error('plugin_download_failed')));
        task.on('pause', (): void => reject(new Error('plugin_download_failed')));
        task.start().catch((error: Error): void => reject(error));
      });
    } finally {
      this.rejectDownload = undefined;
      try { await request.agent.remove(task.tid); } catch (_error) { }
    }
    if (this.cancelled) throw new Error('plugin_download_cancelled');
  }
}
