/// duNote 净化引擎的公开接口。
///
/// 这是纯 Dart 包，不依赖 Flutter。调用 [purifyHtml] / [purifyPlainText] 可脱离 UI
/// 验证转换；本仓库的浏览器入口是 `web/bridge.dart`，编译后暴露 `flowConvert`。
/// parser 只负责 HTML/纯文本 → AST → Markdown；剪贴板、预览及下载由 Web 层处理。
library;

export 'src/adapt/adapter.dart';
export 'src/adapt/office.dart' show restoreOfficeMarkers;
export 'src/ast/nodes.dart';
export 'src/emit/markdown_emitter.dart';
export 'src/normalize/code_normalizer.dart';
export 'src/normalize/heading_levels.dart';
export 'src/normalize/indent.dart' show dedent, detectIndentUnit;
export 'src/normalize/language_indent.dart'
    show IndentStyle, LanguageIndent, languageIndents, normalizeLanguage;
export 'src/parse/html_to_ast.dart';
export 'src/parse/inline_style.dart';
export 'src/parse/math_extractor.dart';
export 'src/parse/structure_inference.dart';
export 'src/pipeline.dart';
export 'src/rules/default_rules.dart';
export 'src/rules/source_detector.dart';
export 'src/rules/source_rules.dart';
export 'src/sanitize/markers.dart';
export 'src/sanitize/sanitizer.dart'
    show
        cleanupChars,
        cleanupLines,
        sanitizeFragment,
        sanitizeHtml,
        stripDataAttributes;
export 'src/transform/rewrite_images.dart';
