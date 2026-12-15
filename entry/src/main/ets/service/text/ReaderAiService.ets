import { common } from '@kit.AbilityKit';
import { JianjianAiMessage, JianjianAiError, JianjianAiErrorCode } from '../../model/JianjianAi';
import { ReaderAiAction } from '../../model/ReaderAi';
import { JianjianAiService } from '../JianjianAiService';
import { ReadingPluginService } from '../ReadingPluginService';
import { LocalTextImage } from './LocalTextImage';

/** 阅读工具复用已保存的 AI 配置；不写入聊天历史，不修改阅读位置。 */
export class ReaderAiService {
  static readonly MAX_SELECTION: number = 20000;
  static readonly MAX_CHAPTER: number = 384000;
  private static readonly CHUNK: number = 12000;
  private client: JianjianAiService = new JianjianAiService();
  private generation: number = 0;

  cancel(): void { this.generation++; this.client.cancel(); }

  static plain(content: string): string {
    return LocalTextImage.speechContent(content).replace(/[ \t]+\n/g, '\n').trim();
  }

  private check(ticket: number): void {
    if (ticket !== this.generation) throw new JianjianAiError(JianjianAiErrorCode.CANCELLED);
  }

  private chunks(text: string): string[] {
    const result: string[] = [];
    for (let start = 0; start < text.length;) {
      let end = Math.min(text.length, start + ReaderAiService.CHUNK);
      if (end < text.length) {
        const paragraph = text.lastIndexOf('\n', end - 1);
        if (paragraph > start + ReaderAiService.CHUNK / 2) end = paragraph + 1;
        const last = text.charCodeAt(end - 1);
        if (last >= 0xD800 && last <= 0xDBFF) end--;
      }
      result.push(text.substring(start, end));
      start = end;
    }
    return result;
  }

  async run(context: common.Context, action: ReaderAiAction, content: string,
    progress: (done: number, total: number, merging: boolean) => void): Promise<string> {
    this.cancel();
    const ticket = this.generation;
    const prompts = ReadingPluginService.instance.assistantPrompts;
    const text = ReaderAiService.plain(content);
    const limit = action === ReaderAiAction.Dictionary ? ReaderAiService.MAX_SELECTION : ReaderAiService.MAX_CHAPTER;
    if (!text) throw new JianjianAiError(JianjianAiErrorCode.INVALID);
    if (text.length > limit) throw new JianjianAiError(JianjianAiErrorCode.TOO_LARGE);
    if (action === ReaderAiAction.Dictionary) {
      progress(0, 1, false);
      const reply = await this.client.chat(context, [new JianjianAiMessage('user', text)],
        prompts.dictionary);
      this.check(ticket);
      return reply;
    }
    let material = text;
    let merging = false;
    while (true) {
      this.check(ticket);
      const chunks = this.chunks(material);
      const replies: string[] = [];
      for (let index = 0; index < chunks.length; index++) {
        this.check(ticket);
        progress(index, chunks.length, merging);
        const prompt = prompts.summaryRules + (merging ? prompts.summaryMerge :
          chunks.length > 1 ? prompts.summaryPart : prompts.summary);
        const reply = await this.client.chat(context, [new JianjianAiMessage('user', chunks[index])], prompt);
        this.check(ticket);
        // 模型不遵循摘要长度约束时明确失败，不能截断后伪装成整章总结。
        if (reply.length > 3000) throw new JianjianAiError(JianjianAiErrorCode.TOO_LARGE);
        replies.push(reply);
        progress(index + 1, chunks.length, merging);
      }
      if (replies.length === 1) return replies[0];
      material = replies.join('\n\n');
      merging = true;
    }
  }
}
