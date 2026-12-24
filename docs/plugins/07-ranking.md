# 07 · 榜单数据与样式

## 首页榜单

声明 `capabilities: ["ranking"]`。导入并启用后，首页右上角出现「榜单」，选中插件后在首页内渲染。可切换其他插件或按返回键回到原首页。下拉刷新重新请求当前页。

静态包把页面放在清单的 `ranking` 字段，参见[古典小说精选](examples/古典小说精选.jtplugin)。页面包含 `children` 数组、`columns`（1 至 6）、`gap`、`background` 和 `title`。每个节点有唯一的字符串 id、type、text。书籍使用 type 为 book 的节点：

| 字段 | 用途 |
|---|---|
| text、target | 展示书名、点击搜索的关键词，均为必填字符串 |
| bookId | 可选，已有简听书籍的本地 ID，提供后点击直达详情；远端站点书号请使用搜索方式 |
| detail、badge | 作者与简介，排名或热度标签 |
| cover、coverWidth、ratio | HTTPS 封面地址、单列封面宽度、宽高比 |
| background、color、radius、fontSize | 卡片底色、文字颜色、圆角、字号 |

## 分类与翻页

动态包使用 script 代替 ranking。首次 input.action 为 home；点击 button 时 target 成为下一页的 action。分类、页码可共同编码在 target 中。下例演示两个分类入口，第二页同理使用 `target:"classic:2"`。网络版由 request 返回相对路径，render 从 jt.body 读取响应。

```js
function render(input, jt) {
  if (input.action === 'home') return [
    {type:'button', id:'a', text:'名著', target:'classic:1'},
    {type:'button', id:'b', text:'诗词', target:'poem:1'}
  ];
  const name = input.action === 'poem:1' ? '唐诗三百首' : '西游记';
  return [{type:'book', id:'1', text:name, target:name}];
}
```

## 脚本插件的自定义输入

[古典名著榜](../../plugins/古典名著榜.jtplugin) 接收 JSON 页面。将下列内容作为一行粘贴到搜索框并提交，替换书单；也可以直接修改脚本内的页面数据。提交普通文字筛选作者和书名。

```json
{
  "title": "我的书单",
  "columns": 2,
  "gap": 12,
  "background": "#F5F2EA",
  "children": [
    {"type":"book","id":"xy","badge":"第 1 名","text":"西游记","detail":"吴承恩","target":"西游记","background":"#E4EBDC","color":"#243829","radius":12,"fontSize":18},
    {"type":"book","id":"hl","badge":"第 2 名","text":"红楼梦","detail":"曹雪芹","target":"红楼梦","background":"#F5E0CE","color":"#50291D","radius":12,"fontSize":18}
  ]
}
```

插件作者也可以通过 request(input) 获取远端数据，render(input,jt) 读取 jt.body 并返回相同结构。分类和翻页由 button 的 target 传递给下一页 action。点击书籍后简听按 target 聚合搜索，用户选择版本。
