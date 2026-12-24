# 13 · 插件包和书源规则分别在哪里导入？

制作榜单、阅读评论或书架样式时，使用简听 JTP 规范，保存为 `.jtplugin`，在「插件中心」导入。提供搜索、详情、目录和正文规则时，使用[公共书源规则](../BOOK_SOURCE_RULES.md)，在「书源管理」导入。

| 输入 | 处理入口 | 当前范围 |
|---|---|---|
| 旧版专用 JSON 包、format 2 归档 | PluginRegistry 和专用服务 | 继续按已有插件 ID 分发 |
| 阅读兼容 JSON、Light Page 原生书源 | 书源管理 → LocalRuleDispatcher → LightSourceBridge | 使用公共解析包处理搜索、发现、详情、目录与正文 |
| JTP format 3 | OpenPluginService | 单文件和 ZIP，八类能力可组合，纯声明式包使用单文件 |

[书源接入插件](10-book-source.md)也可以用 `source(jt)` 生成规则，交由用户导入。导入后，书源在「书源管理」独立维护，解析仍由公共书源包负责。
