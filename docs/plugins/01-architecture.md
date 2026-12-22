# 01 · 运行架构

| 环节 | 代码入口 | 职责 |
|---|---|---|
| 识别 | PluginFilePicker → PluginManager | 识别 format 3，读取清单与脚本；既有模型和专用插件沿用原分发 |
| 注册 | OpenPluginService → transformText(7) | Rust 解析身份与能力，安装后由用户启用 |
| 调用 | PluginRoute → OpenPluginPage | 传入插件 ID 和本次操作，上下文按入口构造 |
| 执行 | OpenPluginService → LocalRuleQuickJsRuntime.execute | 分别执行路径生成与页面生成 |
| 渲染 | transformText(8) → OpenPluginPage | Rust 按能力选择节点，ArkUI V2 使用 LazyForEach 呈现 |
| 播放历史 | OpenPluginService → transformText(9) | 按插件分组，最近选择的剧集排在首位 |
| 订阅 | transformText(10) | 导入订阅清单 |
| 阅读讨论 | ReaderPage → transformText(11) | 原文段落定位、分组和章评聚合 |
| 音乐 | transformText(12) → AudioService | 当前歌曲和播放列表转换为宿主已有播放模型 |

Rust 核心位于 [plugin_core](../../native/rust/plugin_core/src/lib.rs)，由 hsda_core 使用既有 N-API 文本桥调用。脚本只接收可序列化数据。音乐由现有 AudioService 接管，视频实例归视频页面管理。
