# 14 · 订阅协议

在插件中心展开「网络导入与订阅」，填写 HTTPS 地址。单文件 format 3 JSON 选择「安装」，订阅 JSON 选择「添加订阅」。ZIP 包使用本地文件导入。

```json
{
  "format": 1,
  "name": "阅读扩展",
  "plugins": [
    { "id": "example.books", "name": "我的书单", "version": "1.1.0",
      "url": "https://example.org/books.jtplugin", "notes": "增加分类" }
  ]
}
```

点击刷新重新获取该订阅。列表展示目标版本、说明及已装版本。点击安装或已装版本按钮可获取对应包，相同版本按钮置灰。订阅条目的 id 和 version 对应远端包的同名字段。替换后重新启用。删除订阅保留已安装插件。
