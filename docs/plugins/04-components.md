# 04 · 节点字典

每项必填字符串 id、type、text，id 在当前页内唯一且稳定。detail 是可选说明。target 表示点击目标。

| type | 能力 | target | 点击效果 |
|---|---|---|---|
| title、text | 全部 | 省略 | 标题、正文 |
| button | 全部 | 动作名 | 打开下一页 |
| book | ranking、bookSource | 搜索词 | 提供简听 bookId 时进入详情，其余进入聚合搜索 |
| importSource | bookSource | 省略 | 运行 source(jt) 并导入书源 |
| sources | bookSource | 省略 | 打开书源管理 |
| comment | paragraphComment、chapterComment、hotComment | 省略 | 展示段评、章评和热评 |
| track | music | HTTPS 链接 | 进入简听现有播放器 |
| episode | video | HTTPS 链接 | 进入简听视频播放器 |

返回空数组呈现空态。类型、能力组合或必填值错误时，页面展示重试操作。

卡片节点可设置 cover（HTTPS 封面）、coverWidth（单列宽度）、ratio（宽高比）、radius（圆角）、badge（角标）、fontSize、color 和 background。颜色接受 #RRGGBB 或 #AARRGGBB。音乐和视频的 versions 为 {label,url} 数组，分别代表音质和播放线路。
