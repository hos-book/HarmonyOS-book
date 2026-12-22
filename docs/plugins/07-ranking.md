# 07 · 榜单数据与样式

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
