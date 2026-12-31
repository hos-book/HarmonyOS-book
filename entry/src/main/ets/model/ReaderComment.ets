import { ReaderActionHot } from '../service/rulesource/light/upstream/core/book/ReaderActionMarker';

/** 评论坐标始终基于规范化正文，评论数据独立保存。 */
export class ReaderParagraphComment {
  chapterCount?: string;
  preview?: string;
  likes?: string;
  hotUrl?: string;
  hots?: ReaderActionHot[];
  emojis?: Record<string, string>;
  cardOnly?: boolean;
  messages?: ReaderCommentMessages;
  offset: number = 0;
  label: string = '';
  url: string = '';
  title: string = '';
}

export class ReaderCommentChapter {
  content: string = '';
  comments: ReaderParagraphComment[] = [];
  /** 区分旧纯文本缓存与已查询但没有段评的章节。 */
  commentsLoaded: boolean = false;
}

export class CommentCursor {
  plugin: string;
  token: string;
  constructor(plugin: string, token: string) {
    this.plugin = plugin;
    this.token = token;
  }
}

export class ReaderCommentMessage {
  hot?: boolean;
  scope?: string;
  plugin?: string;
  thread?: string;
  id: string = '';
  author: string = '';
  avatar: string = '';
  text: string = '';
  time: string = '';
  likes: string = '';
  replyTo: string = '';
}

export class ReaderCommentMessages {
  cursors: CommentCursor[] = [];
  items: ReaderCommentMessage[] = [];
  empty: boolean = false;
}
