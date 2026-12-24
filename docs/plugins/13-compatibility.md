# 13 · 兼容层边界

| 输入 | 处理入口 | 当前范围 |
|---|---|---|
| 旧版专用 JSON 包、format 2 归档 | PluginRegistry 和专用服务 | 继续按已有插件 ID 分发 |
| 阅读兼容 JSON、Light Page 原生书源 | 书源管理 → LocalRuleDispatcher → LightSourceBridge | 通过书源接入插件的 source(jt) 生成规则并导入 |
| JTP format 3 | OpenPluginService | 单文件和 ZIP，八类能力可组合，纯声明式包使用单文件 |
| 轻页 .qyplugin | 插件中心 | 通过独立的轻页兼容入口导入 |

兼容设计以数据转换为主。网络、存储与播放仍由简听接管。第三方运行时依赖需单独评估；当前可使用作者转换后的 JTP 文件。
