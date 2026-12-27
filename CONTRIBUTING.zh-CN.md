[English](CONTRIBUTING.md) · **简体中文**

# 参与贡献 Flow Markdown Converter

转换或浏览器问题请用[问题反馈表单](https://github.com/flowreadmd/paste-to-markdown/issues/new?template=bug_report.yml)。新增功能先开 issue，说明要完成的任务，再开始实现。

## 源码分工

| 范围 | 源码 |
| --- | --- |
| HTML/纯文本转换 | `lib/src/`；公开 API 在 `lib/dunote_parser.dart` |
| 浏览器桥接 | `web/bridge.dart`：`purifyHtml` / `purifyPlainText` → `flowConvert(html, text)` |
| 剪贴板、编辑、预览、复制/下载 | `web/app.js`、`web/index.html`、`web/style.css` |
| 界面翻译 | `web/locales.js` |
| Dart 编译 JS 与静态页面生成 | `scripts/build.mjs`、`scripts/pages.mjs` |

构建先把 `web/bridge.dart` 编译为 `.dart_tool/engine.js`，再将引擎和 Web 源码复制到 `dist/`。请修改源码，不要手改 `dist/` 或编译后的引擎。可选的 Reader 来自同级仓库的构建产物，不是另一套转换器。

## 验证改动

先按 [README 完成本地准备](README.zh-CN.md#本地运行)。依赖已解析后：

```sh
dart --packages=.dart_tool/package_config.json examples/verify.dart
npm run build
npm test
```

第一条命令调用真实 Dart API，核对[仓库中的示例](examples/README.md)。`npm test` 执行 `test/*.test.mjs`；浏览器检查需要 Google Chrome 和已构建的 `dist/`。现有对照检查会比较六段 HTML 在 Dart 与浏览器编译引擎中的输出。未计划调整依赖时，请保持 lockfile 不变。

修转换问题时，补充能复现的最小输入和输出。改剪贴板或预览时，再检查键盘粘贴、权限被拒后的回退、复制/下载及窄窗口。交付时说明实际跑过哪些检查，还有哪些需要人眼验证。

## 提供脱敏复现

用自造文字和最小 HTML 片段，保留相关标签、class、style 和表格结构，删除姓名、内部链接、文档正文、cookie 和令牌。说明来源应用、浏览器/系统、选中复制还是点击复制按钮、期望与实际 Markdown，以及可见报错。

纯文本已经丢失的富文本格式无法恢复。知道剪贴板是否含 HTML 时请一并注明，不要为了复现一个小问题上传整篇私密文档。
