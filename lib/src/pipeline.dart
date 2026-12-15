/// 净化管线总入口（SPEC §5.1）。
///
/// 各层都能单独测，但顺序只能对一次，所以统一在这里串起来，app 层与 CLI 都只调
/// [purifyHtml] / [purifyPlainText]，不自己拼步骤。
///
/// 与 SPEC §5.1 图示的**唯一差异**：Adapter 排在 Sanitizer 之前。图里写的是
/// 「Sanitizer → Adapter」，但 adapter 的规则全靠 `class` / `style` / `data-src`
/// 定位（§5.4(3)(4)(7)），Sanitizer 一跑这些依据就没了。所以实际顺序是
/// StructureInference / MathExtractor → Adapter → Sanitizer，三者的产出一律落成
/// `data-dunote-*` 穿过白名单（见 `sanitize/markers.dart`）。
///
/// 全流程纯 Dart、无 IO：图片下载与落盘都在 app 层（§5.4(7)）。
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' show parseFragment;

import 'adapt/adapter.dart';
import 'adapt/office.dart';
import 'ast/nodes.dart';
import 'emit/markdown_emitter.dart';
import 'normalize/heading_levels.dart';
import 'parse/html_to_ast.dart';
import 'parse/inline_style.dart';
import 'parse/math_extractor.dart';
import 'parse/structure_inference.dart';
import 'rules/default_rules.dart';
import 'rules/source_detector.dart';
import 'rules/source_rules.dart';
import 'sanitize/sanitizer.dart';

/// 一次净化的全部产出。
class PurifyResult {
  const PurifyResult({
    required this.markdown,
    required this.source,
    this.document,
    this.title,
    this.matchedFingerprints = const [],
    this.imageSources = const [],
    this.isLossy = false,
  });

  /// 落盘正文（不含 Front Matter）。图片仍是原始地址，本地化在 app 层做。
  final String markdown;

  /// 命中的来源标识，同时是 Front Matter 里的 `source`（认不出是 `generic`）。
  final String source;

  /// 中间 AST。图片本地化后 app 层拿它重新 emit，不要去改 Markdown 字符串
  /// —— URL 在输出时被转义过，字符串替换对不上。Markdown 直通路径没有 AST。
  final DocumentNode? document;

  /// 推断出的标题（SPEC §5.4(8)）。前四级都没结果时为 null，
  /// 兜底的 `未命名笔记-时间戳` 由 app 层补 —— parser 不读时钟。
  final String? title;

  final List<String> matchedFingerprints;

  /// 待本地化的图片地址，按文档顺序、已去重（SPEC §5.4(7)）。
  final List<String> imageSources;

  /// true 表示有内容降级了（合并单元格展开、公式没拿到 LaTeX 源码）。
  final bool isLossy;
}

/// HTML → Markdown 全流程。
///
/// [pageTitle] 是剪贴板附带的页面标题（标题推断的第三级）。
PurifyResult purifyHtml(
  String html, {
  RuleSet? rules,
  String? pageTitle,
  MarkdownEmitOptions options = const MarkdownEmitOptions(),
}) {
  final fragment = parseFragment(html);

  // 源码复制（VS Code / Monaco / CodeMirror 等）：整段**源码**被包在一个
  // `white-space: pre` + 等宽字体的壳里，每行一个 `<div>`、空行一个 `<br>`、逐 token
  // 上色。它本质就是 text/plain 源码，只是穿了件带样式的外衣 —— 交给结构推断会把
  // markdown 标记行（`# 标题`）误判成标题、又把字面 `#` 当正文留着，于是阅读态里
  // 标记翻倍。命中就按纯文本还原、走 [purifyPlainText]。
  final sourceCopy = _sourceCodeCopyText(fragment);
  if (sourceCopy != null) {
    return purifyPlainText(sourceCopy, pageTitle: pageTitle);
  }

  final detection = detectSource(fragment, rules: rules ?? defaultRules);
  final sourceRules = detection.rules;

  final office = isOfficeHtml(html);
  // 单格带边框的表是 Word 的提示框，要赶在「每行一格 = 排版表」把它拆平之前认出来。
  if (office) convertCalloutTables(fragment);

  // 排版表格必须在**推断之前**拆掉：`inferStructure` 把整张 `table` 当不可拆的整体
  // 跳过（它里面的字号说明的是排版，不是层级），所以邮件那种「40px 的小标题装在
  // 格子里」的文档，等到 adapter 阶段再拆就已经错过了唯一一次推断机会。
  unwrapLayoutTables(fragment);

  // Word / WPS 的专属整理（`office.dart`）。图片拆段要在推断之前（拆出来的段落要参与
  // 推断）；书签链接要在推断之后（目标是被推断出来的标题时，才认得出它是标题）。
  if (office) {
    // 「一行一 `<div>`、同一视觉行被切成多格」的来源（WPS 把 PDF 文本层倒进剪贴板的
    // 那一种）：先摘掉粘在行首的页脚页码，再按行尾 `\n` 把格子拼回真正的表格，最后才
    // 走后面那些办公文档整理 —— 代码块判定、结构推断都只认段落、不认格子，晚一步就
    // 再也分不出哪格属于哪行了。
    dropPageFooters(fragment);
    rebuildLineTables(fragment);
    splitBlockImages(fragment);
    markTableBorders(fragment);
    // 顺序有讲究：列表先于等宽（项目符号 span 的字体是 Courier New / Symbol，先删掉才不会被
    // 当成行内代码）；代码先于引用 / 分隔线 / 上下标（它们都只看段落，不碰代码块）。
    convertOfficeLists(fragment);
    convertMonospace(fragment);
    convertQuoteParagraphs(fragment);
    convertRuleParagraphs(fragment);
    convertSubSup(fragment);
    convertFootnotes(fragment);
  }

  // 顺序不可换：这两步要读 Sanitizer 会删掉的 class / style / MathML（§5.3）。
  inferStructure(fragment);
  if (office) {
    markTitleParagraphs(fragment);
    resolveBookmarkLinks(fragment);
  }
  unwrapHeadingBold(fragment);
  final maths = extractMath(fragment);

  applyAdapter(fragment, sourceRules);

  // adapter 的结论已经落成 data-dunote-*，所以这里要留着 data 属性。
  final clean = sanitizeFragment(fragment, keepDataAttributes: true);
  final document = liftHeadingLevels(buildDocument(
    clean,
    maths: maths,
    tabWidth: sourceRules.tabWidth,
  ));

  final markdown = restoreOfficeMarkers(emitMarkdown(document, options: options));
  final scan = _scan(document);
  final headings = _headingTitles(document);

  return PurifyResult(
    markdown: markdown,
    source: sourceRules.source,
    document: document,
    // 优先级（SPEC §5.4(8)）：首个 H1 → 首个推断标题 → 页面标题 → 小节名 →
    // 正文首段前 30 字。
    title: headings.real ??
        _clip(pageTitle) ??
        headings.section ??
        _firstText(document),
    matchedFingerprints: detection.matched,
    imageSources: scan.images,
    isLossy: scan.isLossy || maths.any((m) => m.isLossy),
  );
}

/// `text/plain` 分支（SPEC §7.1）。
///
/// 看着像 Markdown 就直通，只做文本级降噪；否则也只做同样的降噪 —— 纯文本本身
/// 就是合法 Markdown，硬加语法只会改写用户复制的内容。两条路的区别只在
/// [PurifyResult.title]：直通时可以信首行的 `#`。
PurifyResult purifyPlainText(
  String text, {
  String? pageTitle,
  bool collectRemoteImages = false,
}) {
  final markdown = cleanupLines(text).trim();
  final body = markdown.isEmpty ? '' : '$markdown\n';
  // 纯文本没有 AST，图片本地化只认这一份。内联 `data:` 图总是要落地（自带字节、
  // 渲染层不认 data scheme）。`http(s)` 外链在 [collectRemoteImages] 时一并收进来
  // 让 app 层下载本地化（剪贴板纯文本粘贴，2026-11-24）。默认路径仍走原来的
  // data 扫描，不受影响；只有打开开关才换用统一扫描（保出现顺序、排除代码块）。
  final images = collectRemoteImages
      ? _markdownImageSources(body, includeRemote: true)
      : _dataUriImageSources(body);
  return PurifyResult(
    markdown: body,
    source: looksLikeMarkdown(markdown) ? 'markdown' : 'text',
    title: _headingLine(markdown) ?? _clip(pageTitle) ?? _firstLine(markdown),
    imageSources: images,
  );
}

/// 围栏代码块 / 行内代码的范围，图片扫描要跳过它们（代码里的 `![](url)` 是示例，不是图）。
final _fencedCode = RegExp(r'```[\s\S]*?```|~~~[\s\S]*?~~~');
final _inlineCode = RegExp(r'`[^`\n]*`');
final _anyImage = RegExp(r'!\[[^\]]*\]\(\s*([^\s()]+)');

/// 扫描正文里所有 `![alt](url)` 的图片地址，按出现顺序去重。
///
/// [includeRemote] 为真时 http(s) 外链一并收——剪贴板纯文本粘贴要本地化它；为假时
/// 只收 `data:`（与 [_dataUriImageSources] 同口径）。跳过的代码片段不算图。
List<String> _markdownImageSources(
  String markdown, {
  required bool includeRemote,
}) {
  final excluded = <(int, int)>[
    for (final m in _fencedCode.allMatches(markdown)) (m.start, m.end),
    for (final m in _inlineCode.allMatches(markdown)) (m.start, m.end),
  ];
  bool excludedAt(int pos) =>
      excluded.any((span) => pos >= span.$1 && pos < span.$2);

  final seen = <String>{};
  final sources = <String>[];
  for (final m in _anyImage.allMatches(markdown)) {
    final url = m.group(1)!;
    final isData = url.startsWith('data:');
    final isRemote = url.startsWith('http://') || url.startsWith('https://');
    if ((!isData && !(includeRemote && isRemote)) || excludedAt(m.start)) {
      continue;
    }
    if (seen.add(url)) sources.add(url);
  }
  return sources;
}

/// Markdown 正文里 `![alt](data:...)` 内联图的地址，按出现顺序去重。
///
/// data URI 的载荷是 base64（`[A-Za-z0-9+/=]`）加 `data:mime;base64,` 头，既不含
/// 空白也不含括号，所以「读到空白 / `(` / `)` 为止」正好圈住整条地址。app 层据此
/// 落盘后，再把这一整条串换成相对路径（见 `rewriteMarkdownImageSources`）。
List<String> _dataUriImageSources(String markdown) {
  final seen = <String>{};
  for (final m in _dataUriImage.allMatches(markdown)) {
    seen.add(m.group(1)!);
  }
  return seen.toList(growable: false);
}

final _dataUriImage = RegExp(r'!\[[^\]]*\]\(\s*(data:[^\s()]+)');

/// 首行是否有 Markdown 特征（SPEC §7.1 的直通判定）。
///
/// 只看首行，且只认「不可能是自然中文行首」的几种记号 —— 判错的代价是把纯文本
/// 当 Markdown 渲染，所以宁可漏判。
bool looksLikeMarkdown(String text) {
  for (final line in text.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    return _markdownLineStart.hasMatch(trimmed);
  }
  return false;
}

final _markdownLineStart = RegExp(
  r'^(#{1,6}\s|[-*+]\s|\d+[.)]\s|>\s|```|~~~|\|.*\||\[.+\]\(.+\)|!\[.*\]\(.+\))',
);

// --- 源码复制探测（SPEC §7.1 的 HTML 变体）--------------------------------

/// 等宽字体族的记号：命中任一就认为这是「代码字体」。
const _monospaceHints = {
  'monospace', 'menlo', 'monaco', 'consolas', 'courier', 'mono',
};

/// 除 `<pre>` / `<code>` 外，靠内联 `white-space: pre` 撑出的行容器都算「一行」。
/// 语义 `<pre>` **不算**：那是网页里真正的代码块，复制过来该保留围栏，不改走纯文本。
const _lineBreakingTags = {
  'div', 'p', 'li', 'tr', 'blockquote',
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
};

/// 若 [fragment] 整篇就是一份「带语法高亮的源码复制」，还原成纯文本返回；否则 null。
///
/// 判据：存在一个 **非 `<pre>`/`<code>`** 的壳，内联样式同时有 `white-space: pre`
/// 与等宽字体，且它装着全篇几乎所有文字（≥ 90%）—— 只包一小段的是普通文档里的
/// 代码块，不能把整篇拽去纯文本路径。
String? _sourceCodeCopyText(DocumentFragment fragment) {
  final total = (fragment.text ?? '').trim().length;
  if (total == 0) return null;

  Element? wrapper;
  void scan(Node node) {
    for (final child in node.nodes) {
      if (child is! Element || wrapper != null) continue;
      final tag = child.localName;
      if (tag != 'pre' && tag != 'code') {
        final ws = styleDeclaration(child, 'white-space');
        final font = styleDeclaration(child, 'font-family');
        if (ws != null &&
            ws.contains('pre') &&
            font != null &&
            _monospaceHints.any(font.contains) &&
            child.text.trim().length >= total * 0.9) {
          wrapper = child;
          return;
        }
      }
      scan(child);
    }
  }

  scan(fragment);
  final root = wrapper;
  return root == null ? null : _reconstructLines(root);
}

/// 把带样式的行容器还原成纯文本：块级子节点各占一行，`<br>` 也断一行。
/// `white-space: pre` 下的缩进空白就在文本节点里，原样留着（代码/列表要靠它）。
String _reconstructLines(Element root) {
  final buffer = StringBuffer();
  void walk(Node node) {
    for (final child in node.nodes) {
      if (child is Text) {
        buffer.write(child.data);
      } else if (child is Element) {
        if (child.localName == 'br') {
          buffer.write('\n');
          continue;
        }
        walk(child);
        if (_lineBreakingTags.contains(child.localName)) buffer.write('\n');
      }
    }
  }

  walk(root);
  return buffer.toString();
}

// --- 标题推断（SPEC §5.4(8)）-------------------------------------------------

/// 常见的「小节名」——命中的标题不拿来当**整篇**的标题。
///
/// 如流（ku）里的长文常常从「## 摘要」起头，而真标题在页面上、**不在剪贴板里**
/// （实测那份样本的 `pageTitle` 是空的）。不滤一遍的话每篇都会被命名成「摘要」。
const _sectionLabels = {
  '摘要', '概要', '概述', '概览', '简介', '前言', '引言', '背景', '目录', '导语',
  'abstract', 'summary', 'overview', 'introduction', 'intro', 'tl;dr', 'tldr',
};

/// 带编号的标题也是小节名 —— 编号本身就是「我是第 N 段」的声明，一篇文章的**总
/// 标题**不会给自己编号。飞书那份样本的首个标题是「1. 简介」、如流那份是
/// 「一，根据问题内容中关键字匹配」，不滤掉就会拿它当整篇的名字。
///
/// 分隔符是必需的，不能只看「开头是数字」：「2026 年度总结」是真标题，
/// 「1. 简介」才是小节。多级编号（`1.3 分层`）例外 —— 那个形状不可能是总标题。
final _numberedSection = RegExp(
  r'^(?:'
  r'\d+(?:\.\d+)+[\s、，．.,)）]' // 1.3 分层
  r'|\d+[、，．.,)）]' // 1. 简介 / 1、简介
  r'|[一二三四五六七八九十]+[、，．.,)）]' // 一，xxx
  r'|第\s*[一二三四五六七八九十百千0-9]+\s*[章节篇讲回条]' // 第三章 xxx
  r')',
);

bool _isSectionLabel(String? title) {
  final text = title?.trim();
  if (text == null || text.isEmpty) return false;
  if (_sectionLabels.contains(text.toLowerCase())) return true;
  return _numberedSection.hasMatch(text);
}

/// 首个真 H1 → 首个推断标题。后面几级不在 AST 里，由调用方按顺序接上
/// —— 顺序不能倒。
///
/// 两级都要跳过 [_isSectionLabel]。整篇只有小节名时它们进 `section`，排在**页面标题
/// 之后**：「摘要」比「正文首行」像个名字，但比不上剪贴板带来的真页面标题。
({String? real, String? section}) _headingTitles(DocumentNode document) {
  String? inferred;
  String? sectionOnly;
  for (final block in document.blocks) {
    if (block is! HeadingNode) continue;
    final text = _clip(_plainText(block.inlines));
    if (text == null) continue;
    if (_isSectionLabel(text)) {
      sectionOnly ??= text;
      continue;
    }
    if (block.level == 1 && !block.inferred) {
      return (real: text, section: sectionOnly);
    }
    inferred ??= text;
  }
  return (real: inferred, section: sectionOnly);
}

/// 最后一级兜底：正文首段的前 30 字，从 **AST** 里取。
///
/// 不读 emit 出来的 Markdown —— 那是渲染产物，表格首行带着 `|`、引用带 `>`、图片
/// 带 `![](…)`。实测两封 QQ 邮件的标题就是这么变成
/// 「| “如果邮件不能正常显示，[请点击这里](http://w」和「| |」的。
///
/// 表格单元格排在最后一档：整篇只剩一张表的文档确实存在，有个名字总比没有好，
/// 但只要还有一句正文就不该轮到它。
String? _firstText(DocumentNode document) {
  String? fromTable;

  String? walk(List<BlockNode> blocks) {
    for (final block in blocks) {
      switch (block) {
        case ParagraphNode(inlines: final list) ||
              HeadingNode(inlines: final list):
          if (_clip(_plainText(list)) case final text?) return text;
        case QuoteNode(:final children):
          if (walk(children) case final text?) return text;
        case ListNode(:final items):
          for (final item in items) {
            if (walk(item.children) case final text?) return text;
          }
        case CodeBlockNode(:final code):
          if (_clip(code) case final text?) return text;
        case MermaidNode(:final source):
          if (_clip(source) case final text?) return text;
        case MathNode(:final tex):
          if (_clip(tex) case final text?) return text;
        case TableNode(:final rows):
          for (final row in rows) {
            for (final cell in row.cells) {
              fromTable ??= _clip(_plainText(cell.inlines));
            }
          }
        default:
          break;
      }
    }
    return null;
  }

  return walk(document.blocks) ?? fromTable;
}

/// 首个非空行若是 ATX 标题，取其文字。
String? _headingLine(String markdown) {
  final line = _firstNonEmptyLine(markdown);
  if (line == null) return null;
  final heading = RegExp(r'^#{1,6}\s+(.+)$').firstMatch(line);
  return heading == null ? null : _clip(heading.group(1));
}

String? _firstLine(String markdown) => _clip(_firstNonEmptyLine(markdown));

String? _firstNonEmptyLine(String markdown) {
  for (final line in markdown.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isNotEmpty) return trimmed;
  }
  return null;
}

/// 截到 30 字（SPEC §5.4(8)「正文首行前 30 字」），按码位截避免切碎中文。
String? _clip(String? raw) {
  final text = raw?.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text == null || text.isEmpty) return null;
  final runes = text.runes.toList(growable: false);
  if (runes.length <= 30) return text;
  return String.fromCharCodes(runes.take(30));
}

String _plainText(List<InlineNode> nodes) {
  final buffer = StringBuffer();
  void walk(List<InlineNode> list) {
    for (final node in list) {
      switch (node) {
        case TextNode(:final text):
          buffer.write(text);
        case CodeSpanNode(:final code):
          buffer.write(code);
        case MathNode(:final tex):
          buffer.write(tex);
        case StrongNode(:final children) ||
              EmphasisNode(:final children) ||
              StrikeNode(:final children) ||
              LinkNode(:final children):
          walk(children);
        case LineBreakNode():
          buffer.write(' ');
        default:
          break;
      }
    }
  }

  walk(nodes);
  return buffer.toString();
}

// --- AST 扫描 ---------------------------------------------------------------

typedef _Scan = ({List<String> images, bool isLossy});

/// 一趟遍历同时收图片与降级标记 —— 两者都要走整棵树，没必要走两遍。
_Scan _scan(DocumentNode document) {
  final images = <String>{};
  var isLossy = false;

  void walkInlines(List<InlineNode> nodes) {
    for (final node in nodes) {
      switch (node) {
        case ImageNode(:final src):
          images.add(src);
        case MathNode(isLossy: true):
          isLossy = true;
        case StrongNode(:final children) ||
              EmphasisNode(:final children) ||
              StrikeNode(:final children) ||
              LinkNode(:final children):
          walkInlines(children);
        default:
          break;
      }
    }
  }

  void walkBlocks(List<BlockNode> nodes) {
    for (final node in nodes) {
      switch (node) {
        case ParagraphNode(inlines: final list) ||
              HeadingNode(inlines: final list):
          walkInlines(list);
        case QuoteNode(:final children):
          walkBlocks(children);
        case ListNode(:final items):
          for (final item in items) {
            walkBlocks(item.children);
          }
        case ImageNode(:final src):
          images.add(src);
        case MathNode(isLossy: true):
          isLossy = true;
        case TableNode(:final rows, isLossy: final lossyTable):
          // 合并单元格展开是有损的（SPEC §5.4(2)）。
          if (lossyTable) isLossy = true;
          for (final row in rows) {
            for (final cell in row.cells) {
              // 单元格只放行内内容 —— Markdown 表格塞不进块级结构。
              walkInlines(cell.inlines);
            }
          }
        default:
          break;
      }
    }
  }

  walkBlocks(document.blocks);
  return (images: images.toList(growable: false), isLossy: isLossy);
}
