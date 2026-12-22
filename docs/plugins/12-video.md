# 12 · 视频源

[随看选集](../../plugins/随看选集.jtplugin) 接收「名称 HTTPS 视频直链」或包含 name、url、subtitles、versions 的 JSON 数组。自制视频源通过 request 获取数据，首页、分类、详情和选集用声明式节点组合。详情按钮的 target 会作为下一页的 action。

```js
return [{
  id:"series-A-01",type:"episode",text:"第 1 集",target:"https://example.org/1.mp4",
  versions:[{label:"线路二 1080p",url:"https://example.org/1-hd.mp4"}],
  subtitles:"1\n00:00:01,000 --> 00:00:03,000\n第一句"
}];
```

同一个插件下每个剧集使用全局唯一的稳定 id。播放器按插件和剧集记忆进度。点击剧集播放，支持时间轴、倍速、展开、旋转、线路与清晰度切换。横向滑动调进度，左半屏上下滑动调亮度，右半屏上下滑动调播放器音量。字幕为内嵌 SRT 或带时间轴的 WebVTT 文本。 点击「播放历史」可在当前插件内重开已选择的剧集；历史列表按最近选择的顺序显示。
