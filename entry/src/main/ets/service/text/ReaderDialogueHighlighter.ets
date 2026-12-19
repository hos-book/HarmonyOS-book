import { ReaderDialogueRules } from '../../model/ReaderDialogueRules';
import { dialogueOffsets } from 'libhsda_core.so';

export class ReaderDialogueRange {
  start: number;
  end: number;
  constructor(start: number, end: number) { this.start = start; this.end = end; }
}

/** 只识别成对引号；以整章计算范围，分页和逐行显示不会丢失引号状态。 */
export class ReaderDialogueHighlighter {
  static ranges(text: string, quotePairs: string = ReaderDialogueRules.DEFAULT): ReaderDialogueRange[] {
    const result: ReaderDialogueRange[] = [];
    const pairs = ReaderDialogueRules.normalize(quotePairs).split('\n').join('');
    if (pairs.length === 0) return result;
    const offsets = new Uint32Array(dialogueOffsets(text, pairs));
    for (let index = 0; index < offsets.length; index += 2) {
      result.push(new ReaderDialogueRange(offsets[index], offsets[index + 1]));
    }
    return result;
  }
}
