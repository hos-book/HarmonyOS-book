# 09 · 章评

启用 [书籍章评](../../plugins/书籍章评.jtplugin)。在插件页提交采集结果，或把数据写入插件脚本的 library 数组：

```json
[{"book":"书名","chapter":"第一章","comments":[{"id":"c1","author":"读者","text":"结尾引出了新的线索。","likes":"23"}]}]
```

远端插件采用[段评采集示例](08-paragraph.md)的三个函数，声明 chapterComment。match(input,jt) 根据书名、作者、章节或作者自己的映射表返回布尔值。仅在匹配时请求数据。render 返回 comment 数组，章评按整章聚合，省略 anchor 和 paragraph。

翻页阅读在章末展示讨论入口；连续阅读在每章最后一行下展示讨论区域。点击查看原生评论列表。未匹配的书籍保持原始阅读布局。
