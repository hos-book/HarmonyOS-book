/** 书源内核与 ArkTS 共享的目录项。 */
export interface TocItem {
  name: string;
  url: string;
  isVip?: boolean;
  isPay?: boolean;
  isVolume?: boolean;
  updateTime?: string;
  duration?: number;
  /** 目录元素独立产生的 @put/脚本变量，供该章节后续正文或音频解析使用。 */
  variables?: Record<string, string>;
}
