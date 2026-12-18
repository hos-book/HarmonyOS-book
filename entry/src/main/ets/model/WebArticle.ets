/** 网页阅读模式的路由参数、抽取块与抽取结果。 */
export class WebArticleRoute {
  url: string = '';

  static of(url: string): WebArticleRoute {
    const value = new WebArticleRoute();
    value.url = url;
    return value;
  }
}

/** 正文块类型：heading=小标题；paragraph=正文段；quote=引用；item=列表项；image=配图。 */
export class WebArticleBlock {
  kind: string = '';
  text: string = '';
  image: string = '';
  alt: string = '';
}

export class WebArticleDocument {
  ok: boolean = false;
  error: string = '';
  title: string = '';
  byline: string = '';
  site: string = '';
  url: string = '';
  blocks: WebArticleBlock[] = [];
}
