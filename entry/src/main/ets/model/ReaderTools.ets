export class ReaderBookmark {
  id: string = '';
  bookId: string = '';
  chapterId: string = '';
  chapterUrl: string = '';
  chapterTitle: string = '';
  resourceIndex: number = 0;
  charOffset: number = 0;
  domPos: string = '';
  preview: string = '';
  createdAt: number = 0;
}

export class ReaderReplaceRule {
  id: string = '';
  name: string = '';
  pattern: string = '';
  replacement: string = '';
  isRegex: boolean = false;
  enabled: boolean = true;
  /** 空字符串表示全部书籍，其余为精确书籍身份。 */
  bookId: string = '';
}

export class ReaderReplacementResult {
  content: string = '';
  stages: number[][] = [];
}

export class ReaderTextDocument {
  content: string = '';
  rawLength: number = 0;
  stages: Uint32Array[] = [];
  failed: boolean = false;

  static original(content: string): ReaderTextDocument {
    const value = new ReaderTextDocument();
    value.content = content;
    value.rawLength = content.length;
    return value;
  }

  // 每四项为原文起止、显示起止。越过结束点后直接取累计偏移。
  private static locate(rows: Uint32Array, offset: number, from: number): number {
    const to = 2 - from;
    let low = 0;
    let high = rows.length / 4;
    while (low < high) {
      const mid = Math.floor((low + high) / 2);
      if (rows[mid * 4 + from + 1] <= offset) low = mid + 1;
      else high = mid;
    }
    const i = low * 4;
    if (i < rows.length && offset >= rows[i + from]) {
      return Math.min(rows[i + to + 1], rows[i + to] + offset - rows[i + from]);
    }
    return i === 0 ? offset : offset + rows[i - 3 + to] - rows[i - 3 + from];
  }

  toDisplay(offset: number): number {
    let result = Math.max(0, Math.min(offset, this.rawLength));
    for (const stage of this.stages) result = ReaderTextDocument.locate(stage, result, 0);
    return Math.max(0, Math.min(result, this.content.length));
  }

  toRaw(offset: number): number {
    let result = Math.max(0, Math.min(offset, this.content.length));
    for (let index = this.stages.length - 1; index >= 0; index--) {
      result = ReaderTextDocument.locate(this.stages[index], result, 2);
    }
    return Math.max(0, Math.min(result, this.rawLength));
  }
}

export class ReaderToolsSnapshot {
  bookmarks: ReaderBookmark[] = [];
  rules: ReaderReplaceRule[] = [];
}
