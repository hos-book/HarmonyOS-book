# 11 · 音乐

[随听歌单](../../plugins/随听歌单.jtplugin) 可提交名称与 HTTPS 音频地址，或提交由 name、url、artist、album、cover、lyrics 和 versions 组成的 JSON 数组。脚本作者在 render 内将歌曲转换为 track 节点：

```js
return [{
  type:"track", id:"song-1", text:"歌名", artist:"歌手", album:"专辑",
  cover:"https://example.org/cover.jpg", target:"https://example.org/audio.mp3",
  lyrics:"[00:02.50]第一行\n[00:05.00]第二行",
  versions:[{label:"高音质",url:"https://example.org/audio.flac"}]
}];
```

Rust 将当前页面的歌曲按顺序组成播放列表，点击歌曲通过 AudioService 进入简听现有播放器。点击封面切换同步歌词，音质按钮按当前进度切换地址。歌词使用 LRC 文本，封面与音频使用 HTTPS 地址。
