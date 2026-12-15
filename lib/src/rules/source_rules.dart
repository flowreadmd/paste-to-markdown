/// adapter 规则外置（SPEC §5.5）。
///
/// 规则写在 JSON 里而不是代码里：平台一改版，只改 JSON + 补黄金用例，不动 Dart。
/// 纯 Dart 包读不到 Flutter asset，所以这里只负责「JSON 文本 → 规则对象」，从哪儿
/// 读由调用方决定（内置默认见 `default_rules.dart`，app 层可以换成用户目录下的
/// 覆盖文件）。
///
/// **占位值一律当作没配。** SPEC 要求指纹与选择器实测填写，未实测的位置留的是
/// `__TODO_P0_实测填写__` 之类的字符串；把它交给 CSS 解析器只会抛异常，所以在
/// 入口处就滤掉 —— 规则没填全时管线要能照常跑通兜底路径。
library;

import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' show parseFragment;

/// 占位标记：以此开头的字符串等同于「这一项还没实测」。
const _placeholderPrefix = '__TODO';

/// 代码块容器的定位规则（SPEC §5.5 `code_block`）。
class CodeBlockRules {
  const CodeBlockRules({
    this.container,
    this.langAttr,
    this.langText,
    this.lineNumberCol,
  });

  factory CodeBlockRules.fromJson(Map<String, Object?> json) => CodeBlockRules(
        container: _selector(json['container']),
        langAttr: _name(json['lang_attr']),
        langText: _selector(json['lang_text']),
        lineNumberCol: _selector(json['line_number_col']),
      );

  /// 代码块容器的 CSS 选择器 —— 飞书的代码块是 `div` 拼出来的，不是 `<pre>`。
  final String? container;

  /// 语言标识所在的属性名。
  final String? langAttr;

  /// 语言标识**写在文字里**时，那个元素的选择器（DeepSeek 的代码块顶栏就是一个
  /// 只装着 `bash` 的 `div`）。读完即整块删掉 —— 它是外壳，不是代码。
  final String? langText;

  /// 行号列的选择器。**能按结构删就不要靠正则猜**：行号列删干净了，
  /// `normalizeCode` 的规则 4 就不必去赌「行首数字是行号还是代码」。
  final String? lineNumberCol;

  bool get isEmpty =>
      container == null &&
      langAttr == null &&
      langText == null &&
      lineNumberCol == null;
}

/// 列表缩进的换算规则（SPEC §5.5 `indent`）。
class IndentRules {
  const IndentRules({this.attr, this.unitPx});

  factory IndentRules.fromJson(Map<String, Object?> json) => IndentRules(
        attr: _name(json['attr']),
        unitPx: _positive(json['unit_px']),
      );

  /// 直接给出层级的属性名（飞书部分版本有）。
  final String? attr;

  /// 没有属性时按 `margin-left` / `padding-left` 的像素数除以这个单位取整。
  final double? unitPx;

  bool get isEmpty => attr == null && unitPx == null;
}

/// 单一来源的全部规则。
class SourceRules {
  const SourceRules({
    required this.source,
    this.fingerprints = const [],
    this.dropSelectors = const [],
    this.quoteSelectors = const [],
    this.codeBlock = const CodeBlockRules(),
    this.langAlias = const {},
    this.tabWidth = 4,
    this.indent = const IndentRules(),
  });

  factory SourceRules.fromJson(Map<String, Object?> json) {
    final normalize = json['code_normalize'] as Map<String, Object?>? ?? const {};
    return SourceRules(
      source: _name(json['source']) ?? 'generic',
      fingerprints: _selectors(json['fingerprints']),
      dropSelectors: _selectors(json['drop_selectors']),
      quoteSelectors: _selectors(json['quote_selectors']),
      codeBlock: CodeBlockRules.fromJson(
          json['code_block'] as Map<String, Object?>? ?? const {}),
      langAlias: _aliasMap(normalize['lang_alias']),
      tabWidth: _positive(normalize['tab_width'])?.round() ?? 4,
      indent:
          IndentRules.fromJson(json['indent'] as Map<String, Object?>? ?? const {}),
    );
  }

  /// 来源标识，同时是 Front Matter 里的 `source` 值。
  final String source;

  /// 判定指纹：**CSS 选择器**，命中任意一条即算这个来源（SPEC §5.2）。
  ///
  /// 只支持合法 CSS，`data-lark-*` 那种属性名前缀匹配写不出来 —— 而调研已确认
  /// 飞书并不输出 `data-lark-*`，等实测语料到了再看要不要加这种匹配。
  final List<String> fingerprints;

  /// 整棵删掉的噪声容器（工具栏、评论锚点、目录）。
  final List<String> dropSelectors;

  /// 「高亮块 / callout」容器：整块换成 `<blockquote>`。
  ///
  /// 各家编辑器的高亮块都是带底色的 `div`（如流是 `.mp-callout-container`），
  /// Markdown 里没有对应语法，最近的等价物是引用块 —— 不换的话它退化成一段普通
  /// 段落，和正文再也分不开（实测那篇如流长文开头的「注：…」就是这样）。
  final List<String> quoteSelectors;

  final CodeBlockRules codeBlock;

  /// 来源专属的语言别名，优先于 `normalizeLanguage` 的内置表。
  final Map<String, String> langAlias;

  final int tabWidth;

  final IndentRules indent;
}

/// 一份完整的规则表。
class RuleSet {
  const RuleSet(this.sources);

  /// 从 JSON 文本解析。接受顶层数组，或 `{"sources": [...]}`。
  factory RuleSet.parse(String json) {
    final decoded = jsonDecode(json);
    final list = decoded is Map<String, Object?> ? decoded['sources'] : decoded;
    return RuleSet([
      for (final item in (list as List).cast<Map<String, Object?>>())
        SourceRules.fromJson(item),
    ]);
  }

  final List<SourceRules> sources;

  SourceRules? bySource(String source) {
    for (final rules in sources) {
      if (rules.source == source) return rules;
    }
    return null;
  }

  /// 兜底规则。表里没有 `generic` 时给一份空规则，而不是抛异常 ——
  /// 规则文件坏了顶多退化成「只做通用清洗」，不该让粘贴整条路死掉。
  SourceRules get generic =>
      bySource('generic') ?? const SourceRules(source: 'generic');
}

String? _name(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty || trimmed.startsWith(_placeholderPrefix)) return null;
  return trimmed;
}

/// 选择器额外要求「能被 CSS 解析器接受」：坏选择器留到查询时才炸，
/// 那时已经在 Isolate 里跑粘贴流程了，不如在加载规则时就丢掉。
String? _selector(Object? value) {
  final name = _name(value);
  if (name == null) return null;
  return _isParsableSelector(name) ? name : null;
}

List<String> _selectors(Object? value) => value is List
    ? [
        for (final item in value)
          if (_selector(item) case final selector?) selector,
      ]
    : const [];

Map<String, String> _aliasMap(Object? value) => value is Map
    ? {
        for (final entry in value.entries)
          if (_name(entry.key) case final key?)
            if (_name(entry.value) case final target?) key.toLowerCase(): target,
      }
    : const {};

double? _positive(Object? value) {
  final number = value is num ? value.toDouble() : null;
  return number != null && number > 0 ? number : null;
}

/// 拿一棵有内容的小树真跑一遍查询。
///
/// 只做语法解析不够：csslib 的求值器对没实现的伪类是**求值时**才抛
/// `UnimplementedError`，树里没有元素就走不到那一步。
final _probe = parseFragment('<div id="i" class="c"><span data-a="b">t</span></div>');

bool _isParsableSelector(String selector) {
  try {
    _probe.querySelector(selector);
    return true;
  } catch (_) {
    return false;
  }
}

/// 用规则里的选择器查询，坏选择器返回空而不是把整条管线炸掉。
///
/// `querySelectorAll` 来自 html 包的私有 mixin `_ParentNode`，没有公开的共同父类型
/// 可用，所以这里手工分派到三种能查询的节点上。
List<Element> selectAll(Node root, String selector) {
  try {
    return switch (root) {
      Element() => root.querySelectorAll(selector),
      DocumentFragment() => root.querySelectorAll(selector),
      Document() => root.querySelectorAll(selector),
      _ => const <Element>[],
    };
  } catch (_) {
    return const [];
  }
}

bool selectAny(Node root, String selector) {
  try {
    return switch (root) {
      Element() => root.querySelector(selector),
      DocumentFragment() => root.querySelector(selector),
      Document() => root.querySelector(selector),
      _ => null,
    } !=
        null;
  } catch (_) {
    return false;
  }
}
