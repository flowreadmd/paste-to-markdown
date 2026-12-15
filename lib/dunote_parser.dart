/// duNote 净化引擎的公开接口。
///
/// 这是**纯 Dart** 包（SPEC §1 关键约束 1）：不 import 任何 Flutter 库，因此可以
/// 脱离 UI 单测，也能被 `bin/dunote_parse.dart` 当 CLI 直接跑。图片本地化、写盘、
/// 主题渲染都在 app 层，parser 只负责 HTML/纯文本 → 统一 AST → Markdown。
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
