import { InfinityLoadingIndicator } from './InfinityLoadingIndicator';
import { ReaderRegionStyle } from '../model/ReaderRegionStyle';
import { ReaderDialogueRules } from '../model/ReaderDialogueRules';
import { ReaderParagraphComment } from '../model/ReaderComment';
import { ReaderCommentLayout } from '../service/text/ReaderCommentLayout';
import { ReaderTapPolicy, ReaderTouchTracker } from '../utils/ReaderTapPolicy';
import { AppColor } from '../theme/Theme';
import { LengthMetrics } from '@kit.ArkUI';
import { emitter } from '@kit.BasicServicesKit';
import { ReaderPalette } from '../model/ReaderTheme';
import { TextToSpeechState } from '../model/TextToSpeechState';
import { OnlineTextPaginator } from '../service/text/OnlineTextPaginator';
import { OnlineTextScrollChapter, OnlineTextScrollDataSource, OnlineTextScrollRow } from '../service/text/OnlineTextScrollDataSource';
import { ReaderSpeechText } from './ReaderSpeechText';
import { ReaderChapterDiscussion } from './ReaderChapterDiscussion';
import { ReaderAutoScrollService } from '../service/text/ReaderAutoScrollService';
import { DiagnosticLogService } from '../service/DiagnosticLogService';
import { ReaderMotionLog } from '../service/text/ReaderMotionLog';
import { EpubPageStyle } from '../service/text/EpubPageStyle';
import { ReaderAiAction } from '../model/ReaderAi';

/** 按真实排版行懒加载的连续正文。只保留当前章附近内容，补章不替换可见正文。 */
@ComponentV2
export struct ReaderContinuousComponent {
  @Event getComments: (chapter: number) => ReaderParagraphComment[] = (): ReaderParagraphComment[] => [];
  @Event getDiscussion: (chapter: number) => ReaderParagraphComment | undefined = (): undefined => undefined;
  @Event onDiscussion: (chapter: number) => void = (): void => {};
  @Event onComment: (chapter: number, comment: ReaderParagraphComment) => void = () => {};
  @Param selectionEnabled: boolean = true;
  @Param selectionRevision: number = 0;
  @Local selectionActive: boolean = false;
  @Event onSelectionChange: (active: boolean) => void = () => {};
  @Event onReadFrom: (chapter: number, offset: number) => void = () => {};
  @Event onExcerpt: (chapter: number, start: number, end: number, text: string) => void = () => {};
  @Event onAi: (chapter: number, action: ReaderAiAction, text: string) => void = () => {};
  @Param tapLeftPercent: number = 33;
  @Param tapRightPercent: number = 33;
  @Param tapTopPercent: number = 33;
  @Param tapBottomPercent: number = 33;
  @Param tapRegions: string = ReaderTapPolicy.DEFAULT;
  private tapTracker: ReaderTouchTracker = new ReaderTouchTracker();
  private touchStartedAt: number = 0;
  private touchStartedSelecting: boolean = false;
  private contentHeight: number = 0;
  @Param keyTurnRequest: number = 0;
  @Param autoScrollReady: boolean = false;
  @Param autoScrollSpeed: number = 20;
  private autoScroll: ReaderAutoScrollService = new ReaderAutoScrollService();
  private autoScrollSavedAt: number = 0;
  @Event onForwardEnd: () => void = (): void => {};
  @Event onAutoPageDelay: () => void = (): void => {};
  @Param revision: number = 0;
  @Param chapterIndex: number = 0;
  @Param content: string = '';
  @Param charOffset: number = 0;
  @Param chapterCount: number = 0;
  @Param chapterStep: number = 1;
  @Param fontFamily: string = '';
  @Param fontWeight: number = 400;
  @Param textAlignment: string = 'justify';
  @Param letterSpacing: number = 0;
  @Param dialogueHighlight: boolean = false;
  @Param dialogueHighlightColor: string = '';
  @Param speechMark: string = 'color';
  @Param searchChapter: number = -1;
  @Param searchStart: number = -1;
  @Param searchEnd: number = -1;
  @Param speechMarkColor: string = '';
  @Param fontSize: number = 18;
  @Param lineHeight: number = 1.9;
  @Param paragraphSpacing: number = 0;
  @Param headingLayout: ReaderRegionStyle = new ReaderRegionStyle();
  @Param chapterHeadingVisible: boolean = true;
  @Param chapterHeadingSize: number = 26;
  @Param chapterHeadingStyle: string = 'plain';
  @Param palette: ReaderPalette = new ReaderPalette();
  @Param speechState: TextToSpeechState = new TextToSpeechState();
  @Param bookId: string = '';
  @Param followOffset: number = -1;
  @Param topGestureInset: number = 0;
  @Event getContent: (index: number) => Promise<string> = async (): Promise<string> => '';
  @Event getTitle: (index: number) => string = (): string => '';
  @Event getEpubStyle: (index: number, offset: number) => EpubPageStyle = (): EpubPageStyle => new EpubPageStyle();
  @Event getKey: (index: number) => string = (index: number): string => `${index}`;
  @Event onPosition: (chapter: number, offset: number, content: string, persist: boolean) => void = () => {};
  @Event onCenterTap: () => void = () => {};
  @Event onScrollStart: () => void = () => {};
  @Event onPageTurn: () => void = () => {};
  private manualScrollPosition: string = '';
  private manualScrollFeedbackGiven: boolean = false;
  @Local previousLoading: boolean = false;
  @Local nextLoading: boolean = false;
  @Local previousFailed: boolean = false;
  @Local nextFailed: boolean = false;
  @Local rowHeight: number = 34.2;
  private source: OnlineTextScrollDataSource = new OnlineTextScrollDataSource();
  private scroller: Scroller = new Scroller();
  private chapters: OnlineTextScrollChapter[] = [];
  private contentWidth: number = 0;
  private motion: ReaderMotionLog | null = null;
  private firstVisible: number = 0;
  private lastVisible: number = 0;
  private serial: number = 0;
  private restoreTimer: number = -1;
  private reflowTimer: number = -1;
  private positionTimer: number = -1;
  private restoring: boolean = false;
  private followingSpeech: boolean = false;
  private restoreTarget: number = -1;
  private disposed: boolean = false;
  private readonly backgroundHandler = (): void => this.reportPosition(true);

  aboutToAppear(): void {
    this.disposed = false;
    emitter.on('app.reader.background', this.backgroundHandler);
    this.syncAutoScroll();
  }

  @Monitor('autoScrollReady')
  private syncAutoScroll(): void {
    this.autoScroll.stop();
    if (!this.autoScrollReady || this.disposed) { this.reportPosition(true); return; }
    this.manualScrollPosition = '';
    this.autoScroll.start(this.getUIContext(), (): void => this.advanceAutoScroll());
  }

  private advanceAutoScroll(): void {
    if (!this.autoScrollReady || this.disposed || this.restoring || this.selectionActive || this.contentHeight <= 0) {
      this.autoScroll.pause();
      return;
    }
    if (this.scroller.isAtEnd()) {
      this.autoScroll.pause();
      const last = this.chapters[this.chapters.length - 1];
      const next = last !== undefined ? last.index + this.chapterStep : -1;
      if (this.nextFailed || next < 0 || next >= this.chapterCount) this.onForwardEnd();
      else this.loadNeighbor(true);
      return;
    }
    this.autoScroll.move(this.scroller, this.autoScrollSpeed * this.rowHeight / 60);
    if (Date.now() - this.autoScrollSavedAt >= 1000) {
      this.autoScrollSavedAt = Date.now();
      this.reportPosition(true);
    }
  }

  @Monitor('headingLayout', 'revision', 'fontFamily', 'fontWeight', 'fontSize', 'lineHeight', 'paragraphSpacing', 'textAlignment', 'letterSpacing', 'chapterHeadingVisible', 'chapterHeadingSize', 'chapterHeadingStyle')
  onRevisionChanged(): void { this.scheduleReset(); }

  private scheduleReset(): void {
    if (this.reflowTimer !== -1) clearTimeout(this.reflowTimer);
    this.reflowTimer = setTimeout((): void => {
      this.reflowTimer = -1;
      this.reset();
    }, 48);
  }

  @Monitor('keyTurnRequest')
  onKeyTurnRequested(): void {
    if (this.disposed || this.restoring || this.contentHeight <= 0) return;
    if (this.keyTurnRequest > 0 && this.scroller.isAtEnd()) {
      const last = this.chapters[this.chapters.length - 1];
      const next = last !== undefined ? last.index + this.chapterStep : -1;
      if (this.nextFailed || next < 0 || next >= this.chapterCount) this.onForwardEnd();
      else this.loadNeighbor(true);
      return;
    }
    this.scrollManualPage(this.keyTurnRequest > 0);
  }

  @Monitor('followOffset')
  onFollowChanged(): void {
    if (this.followOffset < 0 || this.restoring) return;
    const target = this.source.findPosition(this.chapterIndex, this.followOffset);
    if (target >= 0) {
      const row = this.source.getData(target);
      const top = this.scroller.getItemRect(target).y + this.getUIContext().px2vp(row.yForOffset(this.followOffset));
      if (target >= this.firstVisible && target <= this.lastVisible && top >= 0 && top < this.contentHeight * 0.8) return;
      this.manualScrollPosition = '';
      this.followingSpeech = true;
      this.scrollToCharacter(target, this.followOffset);
    }
  }

  private scrollToCharacter(target: number, offset: number): void {
    this.scroller.scrollToIndex(target, false, ScrollAlign.START);
    const row = this.source.getData(target);
    if (row !== undefined) this.scroller.scrollBy(0, this.getUIContext().px2vp(row.yForOffset(offset)));
  }

  private visibleCharacter(row: OnlineTextScrollRow): number {
    const top = this.scroller.getItemRect(this.firstVisible).y;
    return row.offsetAtY(this.getUIContext().vp2px(Math.max(0, -top)));
  }

  aboutToDisappear(): void {
    this.finishScrollLog();
    this.autoScroll.stop();
    this.reportPosition(true);
    emitter.off('app.reader.background', this.backgroundHandler);
    this.disposed = true;
    if (this.positionTimer !== -1) clearTimeout(this.positionTimer);
    if (this.reflowTimer !== -1) clearTimeout(this.reflowTimer);
    this.serial++;
    if (this.restoreTimer !== -1) clearTimeout(this.restoreTimer);
  }

  private makeChapter(index: number, content: string): OnlineTextScrollChapter {
    const ui = this.getUIContext();
    const fontPx = ui.fp2px(this.fontSize);
    this.rowHeight = ui.px2vp(fontPx) * this.lineHeight;
    // 连续模式按自然段构建列表项，段内保留每行的原文位置。
    const title = this.chapterHeadingVisible ? this.getTitle(index) : '';
    const headingPx = ui.fp2px(this.chapterHeadingSize);
    const comments = this.getComments(index);
    const commentOffsets = comments.filter(ReaderCommentLayout.hasBubble).map((item: ReaderParagraphComment): number => item.offset);
    const hotOffsets = comments.filter((item: ReaderParagraphComment): boolean => !!item.preview)
      .map((item: ReaderParagraphComment): number => item.offset);
    const started = DiagnosticLogService.isEnabled() ? Date.now() : 0;
    const lines = OnlineTextPaginator.paginate(content, ui.vp2px(Math.max(1, this.contentWidth)), 1, fontPx, this.lineHeight, this.fontFamily, this.fontWeight, this.textAlignment, this.paragraphSpacing, ui.vp2px(this.letterSpacing), title, headingPx, this.chapterHeadingStyle,
      commentOffsets, ui.vp2px(ReaderCommentLayout.ICON_SIZE + 2), ReaderDialogueRules.DEFAULT, this.headingLayout.pixels(ui.vp2px(1)), true,
      0, hotOffsets, ui.vp2px(ReaderCommentLayout.HOT_CARD_HEIGHT));
    if (started) DiagnosticLogService.info('reader.paginate',
      `chapter=${index + 1} continuous=true rows=${lines.length} ms=${Date.now() - started}`);
    const chapter = OnlineTextScrollChapter.create(index, this.getKey(index), content, lines);
    chapter.layoutSignature = `${JSON.stringify(this.headingLayout)}:${this.contentWidth}:${fontPx}:${this.fontFamily}:${this.fontWeight}:${this.lineHeight}:${this.textAlignment}:${this.paragraphSpacing}:${this.letterSpacing}:${title}:${headingPx}:${this.chapterHeadingStyle}`;
    return chapter;
  }

  private reset(): void {
    this.manualScrollPosition = '';
    if (this.contentWidth <= 0 || this.disposed) return;
    this.autoScroll.pause();
    const ticket = ++this.serial;
    if (this.restoreTimer !== -1) clearTimeout(this.restoreTimer);
    this.restoring = true;
    this.previousLoading = false;
    this.nextLoading = false;
    this.previousFailed = false;
    this.nextFailed = false;
    // 字体重排保留已加载的相邻章节，避免清空后再次前插上一章改变恢复锚点。
    const retained = this.chapters.find((item: OnlineTextScrollChapter): boolean =>
      item.index === this.chapterIndex && item.content === this.content);
    const nextChapters: OnlineTextScrollChapter[] = retained !== undefined ?
      this.chapters.map((item: OnlineTextScrollChapter): OnlineTextScrollChapter =>
        this.makeChapter(item.index, item.content)) : [this.makeChapter(this.chapterIndex, this.content)];
    const sameLayout = this.source.totalCount() > 0 && nextChapters.length === this.chapters.length && nextChapters.every(
      (chapter: OnlineTextScrollChapter, index: number): boolean => {
        const previous = this.chapters[index];
        return chapter.index === previous.index && chapter.content === previous.content &&
          chapter.layoutSignature === previous.layoutSignature &&
          chapter.rows.find((row: OnlineTextScrollRow): boolean => !row.heading)?.page.layoutKey ===
          previous.rows.find((row: OnlineTextScrollRow): boolean => !row.heading)?.page.layoutKey;
      });
    this.chapters = nextChapters;
    if (!sameLayout) {
      const rows: OnlineTextScrollRow[] = [];
      for (const chapter of this.chapters) rows.push(...chapter.rows);
      this.source.reset(rows);
    }
    const target = Math.max(0, this.source.findPosition(this.chapterIndex, this.charOffset));
    this.restoreTarget = target;
    this.firstVisible = target;
    this.lastVisible = target;
    this.restoreTimer = setTimeout((): void => {
      this.restoreTimer = -1;
      if (this.disposed || ticket !== this.serial) return;
      this.scrollToCharacter(target, this.charOffset);
      // 等待列表确认目标行；不让重排过程中旧索引回调覆盖章节/字符位置。
      this.loadNeighbor(true);
    }, 0);
  }

  private chapterLimit(): number {
    // 极短的扉页也必须能够填满视口，否则固定五章会使列表无法继续滚动。
    return Math.max(5, Math.ceil(this.contentHeight / Math.max(1, this.rowHeight * 2)) + 4);
  }

  private async loadNeighbor(forward: boolean): Promise<void> {
    // 后追加不会改变恢复目标索引；恢复期间仅禁止前插。
    if (this.disposed || (this.restoring && !forward) || this.chapters.length === 0 ||
      this.chapters.length >= this.chapterLimit()) return;
    if (forward ? this.nextLoading || this.nextFailed : this.previousLoading || this.previousFailed) return;
    const edge = this.chapters[forward ? this.chapters.length - 1 : 0];
    const index = edge.index + (forward ? this.chapterStep : -this.chapterStep);
    if (index < 0 || index >= this.chapterCount) return;
    const ticket = this.serial;
    if (forward) this.nextLoading = true;
    else this.previousLoading = true;
    try {
      const content = await this.getContent(index);
      if (ticket !== this.serial || this.disposed || this.chapters.length >= this.chapterLimit()) return;
      const chapter = this.makeChapter(index, content);
      if (forward) {
        this.chapters.push(chapter);
        this.source.insert(this.source.totalCount(), chapter.rows);
      } else {
        this.chapters.unshift(chapter);
        this.firstVisible += chapter.rows.length;
        this.lastVisible += chapter.rows.length;
        this.source.insert(0, chapter.rows);
      }
    } catch (_error) {
      if (ticket !== this.serial || this.disposed) return;
      if (forward) this.nextFailed = true;
      else this.previousFailed = true;
    } finally {
      if (ticket === this.serial && !this.disposed) {
        if (forward) this.nextLoading = false;
        else this.previousLoading = false;
        this.onAutoPageDelay();
        // 内容不足一屏时可能没有新的索引事件，继续补齐视口，仍受章节窗口限制。
        if (forward && this.source.totalCount() < Math.ceil(this.contentHeight / Math.max(1, this.rowHeight)) + 2) {
          this.loadNeighbor(true);
        }
      }
    }
  }

  private visiblePositionKey(): string {
    const row = this.source.getData(this.firstVisible);
    return row === undefined ? '' : `${row.chapterIndex}:${this.visibleCharacter(row)}`;
  }

  private beginManualScroll(): void {
    if (this.restoring || this.followingSpeech || this.autoScrollReady || this.selectionActive || this.disposed) return;
    if (this.manualScrollPosition.length === 0) {
      this.manualScrollPosition = this.visiblePositionKey();
      this.manualScrollFeedbackGiven = false;
    }
  }

  private scrollManualPage(forward: boolean): void {
    if (this.restoring || this.selectionActive || this.disposed || this.contentHeight <= 0) return;
    const canMove = forward ? !this.scroller.isAtEnd() : this.scroller.currentOffset().yOffset > 0;
    if (!canMove) return;
    this.beginManualScroll();
    this.manualScrollFeedbackGiven = true;
    this.onPageTurn();
    this.onScrollStart();
    this.scroller.scrollBy(0, (forward ? 1 : -1) * this.contentHeight * 0.85);
  }

  private finishScrollLog(): void {
    if (this.motion === null) return;
    const row = this.source.getData(this.firstVisible);
    this.motion.finish(`chapter=${(row?.chapterIndex ?? this.chapterIndex) + 1} row=${this.firstVisible}`,
      row === undefined && this.content.length > 0);
    this.motion = null;
  }

  private completeManualScroll(): void {
    const previous = this.manualScrollPosition;
    const feedbackGiven = this.manualScrollFeedbackGiven;
    this.manualScrollPosition = '';
    this.manualScrollFeedbackGiven = false;
    if (this.restoring || this.followingSpeech || this.autoScrollReady || this.selectionActive || this.disposed) return;
    const current = this.visiblePositionKey();
    if (!feedbackGiven && previous.length > 0 && current.length > 0 && previous !== current) this.onPageTurn();
  }

  private reportPosition(persist: boolean): void {
    if (persist && this.positionTimer !== -1) {
      clearTimeout(this.positionTimer);
      this.positionTimer = -1;
    }
    if (this.restoring || this.disposed) return;
    const row = this.source.getData(this.firstVisible);
    if (row === undefined) return;
    const chapter = this.chapters.find((item: OnlineTextScrollChapter): boolean => item.index === row.chapterIndex);
    if (chapter !== undefined) this.onPosition(row.chapterIndex, this.visibleCharacter(row), chapter.content, persist);
  }

  private schedulePositionReport(): void {
    if (this.positionTimer === -1) {
      this.positionTimer = setTimeout((): void => {
        this.positionTimer = -1;
        this.reportPosition(false);
      }, 150);
    }
  }

  private visibleChanged(first: number, last: number): void {
    if (first < 0) return;
    if (this.restoring) {
      if (this.restoreTimer !== -1) return;
      const clampedAtEnd = first <= this.restoreTarget && last >= this.restoreTarget &&
        last === this.source.totalCount() - 1;
      if (first !== this.restoreTarget && !clampedAtEnd) return;
      this.restoring = false;
      this.restoreTarget = -1;
      this.firstVisible = first;
      this.lastVisible = last;
      this.loadNeighbor(true);
      return;
    }
    this.firstVisible = first;
    this.lastVisible = last;
    this.schedulePositionReport();
    this.trimChapters();
    if (this.firstVisible < 24) this.loadNeighbor(false);
    if (this.lastVisible >= this.source.totalCount() - 24) this.loadNeighbor(true);
  }

  private trimChapters(): void {
    // 仅移除可见区之外的章节。增删通知配合 maintainVisibleContentPosition 保持视觉锚点。
    const first = this.source.getData(this.firstVisible);
    const last = this.source.getData(this.lastVisible);
    if (first === undefined || last === undefined) return;
    while (this.chapters.length > 3 &&
      Math.abs(this.chapters[0].index - first.chapterIndex) > 1 &&
      this.chapters[0].index !== last.chapterIndex) {
      const removed = this.chapters.shift();
      if (removed === undefined) break;
      this.firstVisible -= removed.rows.length;
      this.lastVisible -= removed.rows.length;
      this.source.remove(0, removed.rows.length);
    }
    while (this.chapters.length > 3 &&
      Math.abs(this.chapters[this.chapters.length - 1].index - last.chapterIndex) > 1 &&
      this.chapters[this.chapters.length - 1].index !== first.chapterIndex) {
      const removed = this.chapters.pop();
      if (removed === undefined) break;
      this.source.remove(this.source.totalCount() - removed.rows.length, removed.rows.length);
    }
  }

  private retry(forward: boolean): void {
    if (forward) this.nextFailed = false;
    else this.previousFailed = false;
    this.loadNeighbor(forward);
  }

  @Builder
  loadIndicator(forward: boolean): void {
    Row({ space: 6 }) {
      if (forward ? this.nextFailed : this.previousFailed) {
        Button($r('app.string.reader_scroll_retry'))
          .fontSize(12).fontColor(AppColor.OnBrand).backgroundColor(AppColor.Brand)
          .onClick((): void => this.retry(forward))
      } else if (forward ? this.nextLoading : this.previousLoading) {
        InfinityLoadingIndicator({ indicatorSize: 20 })
      }
    }
    .padding(4)
    .align(forward ? Alignment.BottomEnd : Alignment.TopEnd)
  }

  build() {
    Stack() {
      List({ scroller: this.scroller, space: 0 }) {
        LazyForEach(this.source, (row: OnlineTextScrollRow) => {
          ListItem() {
            Column() {
              ReaderSpeechText({
                searchStart: row.chapterIndex === this.searchChapter ? this.searchStart : -1,
                searchEnd: row.chapterIndex === this.searchChapter ? this.searchEnd : -1,
                comments: this.getComments(row.chapterIndex),
                onComment: (comment: ReaderParagraphComment): void => this.onComment(row.chapterIndex, comment),
                epubStyle: this.getEpubStyle(row.chapterIndex, row.startOffset),
                letterSpacing: this.letterSpacing, dialogueHighlight: this.dialogueHighlight, dialogueHighlightColor: this.dialogueHighlightColor, speechMark: this.speechMark, speechMarkColor: this.speechMarkColor,
                selectionEnabled: this.selectionEnabled,
                selectionRevision: this.selectionRevision,
                onSelectionChange: (active: boolean): void => {
                  this.selectionActive = active;
                  if (active) this.autoScroll.pause();
                  this.onSelectionChange(active);
                },
                onReadFrom: (offset: number): void => this.onReadFrom(row.chapterIndex, offset),
                onExcerpt: (start: number, end: number, text: string): void => this.onExcerpt(row.chapterIndex, start, end, text),
                onAi: (action: ReaderAiAction, text: string): void => this.onAi(row.chapterIndex, action, text),
                page: row.page, text: row.text, source: row.source, sourceStart: row.startOffset,
                fontFamily: this.fontFamily, fontWeight: this.fontWeight,
                state: this.speechState, fontSize: this.fontSize, lineHeight: this.lineHeight, palette: this.palette,
                highlightEnabled: this.speechState.bookId === this.bookId && this.speechState.chapterIndex === row.chapterIndex
              })
                .width('100%').height(this.getUIContext().px2vp(row.page.layoutHeight))
                .margin({ top: this.getUIContext().px2vp(row.page.headingTop), bottom: this.getUIContext().px2vp(row.page.trailingSpacing) })
              if (row.endsChapter && this.getDiscussion(row.chapterIndex)) {
                ReaderChapterDiscussion({
                  comment: this.getDiscussion(row.chapterIndex), palette: this.palette,
                  onOpen: (): void => this.onDiscussion(row.chapterIndex)
                })
              }
            }.width('100%')
          }
        }, (row: OnlineTextScrollRow): string => row.key)
      }
      .width('100%').height('100%')
      .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(12) })
      .scrollBar(BarState.Off)
      .enableScrollInteraction(!this.selectionActive)
      .edgeEffect(EdgeEffect.None)
      .cachedCount(12)
      .maintainVisibleContentPosition(true)
      .onSizeChange((_old: SizeOptions, size: SizeOptions): void => {
        if (typeof size.height === 'number') this.contentHeight = size.height;
        if (typeof size.width !== 'number' || size.width <= 0 || Math.abs(this.contentWidth - size.width) < 0.5) return;
        this.contentWidth = size.width;
        this.scheduleReset();
      })
      .onTouchIntercept((event: TouchEvent): HitTestMode => {
        const touch = event.touches[0];
        return touch !== undefined && touch.y < this.topGestureInset ? HitTestMode.None : HitTestMode.Default;
      })
      .onScrollIndex((first: number, last: number): void => this.visibleChanged(first, last))
      .onDidScroll((_scrollOffset: number, _scrollState: ScrollState): void => {
        this.motion?.drawn();
        this.schedulePositionReport();
      })
      .onReachEnd((): void => { this.loadNeighbor(true); })
      .onReachStart((): void => { this.loadNeighbor(false); })
      .onTouch((event: TouchEvent): void => {
        if (event.type === TouchType.Down) this.autoScroll.setTouching(true);
        else if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.autoScroll.setTouching(false);
        this.tapTracker.update(event);
        if (event.type === TouchType.Down) {
          this.followingSpeech = false;
          this.touchStartedAt = Date.now();
          this.touchStartedSelecting = this.selectionActive;
        }
        // 索引未变化时平台不会重复上报；完成定位后的首次真实触摸解除恢复锁。
        if (event.type === TouchType.Down && this.restoreTimer === -1) {
          this.restoring = false;
          this.restoreTarget = -1;
        }
        if (event.type === TouchType.Up && !this.touchStartedSelecting && !this.selectionActive &&
          Date.now() - this.touchStartedAt < 500 && this.tapTracker.canTap()) {
          const touch = event.changedTouches[0] ?? event.touches[0];
          if (touch !== undefined) {
            const action = ReaderTapPolicy.resolve(this.tapRegions, touch.x,
              touch.y - this.topGestureInset, this.contentWidth, this.contentHeight - this.topGestureInset,
              this.tapLeftPercent, this.tapRightPercent, this.tapTopPercent, this.tapBottomPercent);
            if (action === 1) this.onCenterTap();
            else if (action === 0 || action === 2) {
              this.scrollManualPage(action === 2);
            }
          }
        }
      })
      .onScrollStart((): void => {
        if (!this.restoring && !this.followingSpeech && !this.autoScrollReady &&
          this.motion === null && DiagnosticLogService.isEnabled()) {
          const row = this.source.getData(this.firstVisible);
          this.motion = new ReaderMotionLog(this.getUIContext(), 'scroll',
            `chapter=${(row?.chapterIndex ?? this.chapterIndex) + 1} row=${this.firstVisible} mode=vertical` +
            ` font=${this.fontSize} sizeVp=${this.contentWidth}x${this.contentHeight}`);
          this.motion.mark('scroll');
        }
        this.tapTracker.cancel();
        if (!this.restoring && !this.followingSpeech && !this.autoScrollReady) {
          this.beginManualScroll();
          this.onScrollStart();
        }
      })
      .onScrollStop((): void => {
        this.finishScrollLog();
        this.completeManualScroll();
        if (this.autoScrollReady) return;
        if (this.followingSpeech) { this.followingSpeech = false; return; }
        this.reportPosition(true);
        this.onAutoPageDelay();
      })
      this.loadIndicator(false)
      this.loadIndicator(true)
    }
    .width('100%').height('100%')
  }
}
