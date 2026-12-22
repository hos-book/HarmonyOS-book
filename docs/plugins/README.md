# 简听插件开发手册 · JTP 1

面向 HarmonyOS 客户端。开放包采用 format 3，扩展名为 .jtplugin。协议版次和包格式独立编号。以下区分当前实现与规划能力。

## 第一个插件

把下方 UTF-8 文本保存为 hello.jtplugin，在「插件中心」右上角导入，打开开关并点击「榜单」。点击书名进入简听搜索。

```json
{
  "format": 3,
  "id": "example.books",
  "name": "我的书单",
  "version": "1.0.0",
  "capabilities": ["ranking"],
  "script": "function render(input, jt) { return [{id:'one',type:'book',text:'西游记',target:'西游记'}]; }"
}
```

## 阅读路线

1. [架构与数据流](01-architecture.md) · [包格式](02-manifest.md) · [声明式 UI](03-ui.md) · [组件手册](04-components.md)
2. [脚本 SDK](05-sdk.md) · [授权范围](06-permissions.md)
3. [榜单](07-ranking.md) · [段评](08-paragraph.md) · [章评](09-chapter.md) · [书源](10-book-source.md) · [音乐](11-music.md) · [视频](12-video.md)
4. [生态兼容范围](13-compatibility.md) · [网络导入与订阅](14-subscription.md)

[六份可编辑的单文件插件](../../plugins/)分别演示自定义榜单、书源接入、采集数据匹配、歌单与视频选集。应用内操作以实机验证结果为准。
