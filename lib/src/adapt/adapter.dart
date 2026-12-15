/// 来源专属修正（SPEC §5.1 步骤⑤、§5.4(3)(4)(7)）。
///
/// 跑在 Sanitizer **之前**：这里要读的 `class` / `style` / `data-src` 全都会被清洗
/// 掉，结论必须先落成 `data-dunote-*` 标记或直接改写 DOM 结构。
///
/// 三个 adapter（飞书 / AI 对话 / generic）共用这一段代码，差异全在 JSON 规则里
/// （SPEC §5.5）—— 平台改版只改 JSON，不动 Dart。规则项没填（或还是占位）时对应
/// 步骤自动跳过，所以规则空着也不会出错，只是少做几步修正。
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' show parseFragment;

import '../parse/inline_style.dart';
import '../rules/source_rules.dart';
import '../sanitize/markers.dart';

/// 就地修正 [fragment]。
void applyAdapter(DocumentFragment fragment, SourceRules rules) {
  _dropNoise(fragment, rules);
  _liftQuotes(fragment, rules);
  _liftLazyImages(fragment);
  _rebuildCodeBlocks(fragment, rules);
  markFenceLanguages(fragment, rules);
  _markIndent(fragment, rules);
  _nestLists(fragment);
}

DocumentFragment applyAdapterToHtml(String html, SourceRules rules) {
  final fragment = parseFragment(html);
  applyAdapter(fragment, rules);
  return fragment;
}

/// 工具栏、评论锚点、目录这类容器：拆壳会把里面的按钮文案漏进正文，所以整棵删。
void _dropNoise(DocumentFragment fragment, SourceRules rules) {
  for (final selector in rules.dropSelectors) {
    for (final element in selectAll(fragment, selector)) {
      element.remove();
    }
  }
}

/// 高亮块 / callout → `<blockquote>`（见 [SourceRules.quoteSelectors] 与内置
/// [_builtinCalloutSelectors]），并把类型落成 [calloutTypeAttribute]（F2.18）。
///
/// 换标签而不是包一层：这些容器自己是 `div`，多包一层会让里面的段落多一级嵌套。
/// **紧跟在 `_dropNoise` 之后**跑 —— 高亮块里常挂着编辑器的空选区壳，先删掉再换
/// 标签，引用块里就不会多出一个空段落。**嵌套的只处理最外层**：里外都换会得到
/// `> >` 两级引用。
///
/// 类型（note/tip/important/warning/caution）从各家写法里提：Obsidian `data-callout`、
/// 如流 `data-callout-theme`、GitHub class `markdown-alert-*`；认得出就标到
/// [calloutTypeAttribute]（穿过 Sanitizer，`html_to_ast` 读进 `QuoteNode.alertType`、
/// emit 成 `> [!TYPE]`）。认不出的 callout 退回**无类型普通引用**（保持旧行为）。
void _liftQuotes(DocumentFragment fragment, SourceRules rules) {
  final matches = <Element>[];
  // per-source quote 容器（如流 `.mp-callout-container`）：无条件 lift（保持旧行为；
  // 类型认得出就一并带上）。
  for (final selector in rules.quoteSelectors) {
    for (final element in selectAll(fragment, selector)) {
      if (!matches.contains(element)) matches.add(element);
    }
  }
  // 内置跨源 callout（Obsidian / GitHub）：**仅在认得出类型时**才 lift —— 没类型的裸
  // `div.callout` 不动，免得把随手拿 callout 当样式类的普通块也变成引用（于是「没配
  // quote_selectors 的裸高亮块退普通段落」这条旧行为仍成立）。
  for (final selector in _builtinCalloutSelectors) {
    for (final element in selectAll(fragment, selector)) {
      if (!matches.contains(element) && _calloutType(element) != null) {
        matches.add(element);
      }
    }
  }
  // 先把最外层挑完再动 DOM：换完外层之后内层的祖先链已经指向新建的 `blockquote`。
  final outermost = [
    for (final element in matches)
      if (!matches.any((other) => other != element && _contains(other, element)))
        element,
  ];
  for (final element in outermost) {
    final type = _calloutType(element);
    final quote = Element.tag('blockquote');
    if (type != null) quote.attributes[calloutTypeAttribute] = type;
    for (final node in _calloutContent(element)) {
      node.remove();
      quote.append(node);
    }
    element.replaceWith(quote);
  }
}

/// 内置的跨源 callout 选择器（不进 per-source JSON，哪个来源都认）：Obsidian 的
/// `div.callout`、GitHub 渲染出的 `.markdown-alert`。如流的 `.mp-callout-container`
/// 走 per-source `quoteSelectors`。
const _builtinCalloutSelectors = ['div.callout', '.markdown-alert'];

/// 各家 callout 类型关键字 → 我们的五类（app F2.18 只认这五个）。认不出的键一律落
/// `note`（callout 容器已经确认是 callout，给个默认类型总比丢回普通段落好）。
const _calloutTypeMap = <String, String>{
  'note': 'note', 'info': 'note', 'abstract': 'note', 'summary': 'note',
  'tldr': 'note', 'todo': 'note', 'quote': 'note', 'cite': 'note',
  'example': 'note',
  'tip': 'tip', 'hint': 'tip', 'success': 'tip', 'check': 'tip', 'done': 'tip',
  'important': 'important', 'question': 'important', 'help': 'important',
  'faq': 'important',
  'warning': 'warning', 'attention': 'warning',
  'caution': 'caution', 'danger': 'caution', 'error': 'caution',
  'failure': 'caution', 'fail': 'caution', 'missing': 'caution', 'bug': 'caution',
};

/// 从 callout 容器上认类型；认不出返回 null（退回无类型普通引用）。
String? _calloutType(Element element) {
  final raw = (element.attributes['data-callout'] ??
          element.attributes['data-callout-theme'])
      ?.trim()
      .toLowerCase();
  if (raw != null && raw.isNotEmpty) return _calloutTypeMap[raw] ?? 'note';
  final classes = element.attributes['class']?.toLowerCase() ?? '';
  final match = RegExp(r'markdown-alert-([a-z]+)').firstMatch(classes);
  if (match != null) return _calloutTypeMap[match.group(1)!] ?? 'note';
  return null;
}

/// callout 的正文节点：Obsidian / GitHub 把标题（「Note」字样）单放在
/// `.callout-content` 之外的标题块里，只搬正文、把标题行丢掉，否则「Note」会漏进
/// 引用正文。如流那种没有标题块的，整体搬（= 旧行为）。
List<Node> _calloutContent(Element element) {
  final content = element.querySelector('.callout-content');
  if (content != null) return content.nodes.toList();
  return [
    for (final node in element.nodes.toList())
      if (!(node is Element &&
          (node.classes.contains('callout-title') ||
              node.classes.contains('markdown-alert-title'))))
        node,
  ];
}

/// 用来排版的表格 → 拆成普通块（**不**当数据表格）。
///
/// HTML 邮件、老网页、公众号模板都用嵌套 `<table>` 摆版面而不是放数据。实测一封
/// QQ 邮箱的营销邮件有 22 张表、嵌套三层、一个 `<th>` 都没有，原先整封信被转成
/// **一张 1 列 17 行的 GFM 表**，标题、图片、列表全埋在单元格里 —— 整篇结构报废。
///
/// 判据先看「有没有表头」：`<th>` / `<thead>` 是「这是数据」的明确声明（GitHub 的
/// 对照表、飞书的 9 张表都有），有就一定不动。剩下的按排版特征认：
/// - `role="presentation"`：作者自己说了这是排版；
/// - 里面还套着表格：数据表格不会自己套自己；
/// - 每行只有一格：一列的「表」不承载任何对照关系，转成表格只是加一堵竖线；
/// - `border=0` 且 `cellspacing/cellpadding=0`：邮件模板的标准写法。
///
/// 反例（必须**不**命中）：ima 笔记那张表也没有 `<th>`（表头只有底色），但它
/// `border="1"`、两列、不嵌套 —— 靠上面三条都不会误判。
///
/// **跑在 `applyAdapter` 之外、`inferStructure` 之前**（见 `pipeline.dart`）：这是与
/// 来源无关的结构归一，而且伪标题推断把 `table` 整块跳过，拆晚了就白拆。
void unwrapLayoutTables(DocumentFragment fragment) {
  // 先把判断做完再动手：拆了外层之后内层的「有没有被套」就看不出来了。
  final layout = [
    for (final table in fragment.querySelectorAll('table'))
      if (_looksLikeLayout(table)) table,
  ];
  for (final table in layout) {
    table.replaceWith(_flattenTable(table));
  }
}

bool _looksLikeLayout(Element table) {
  if (_ownDescendants(table).any(
    (e) => e.localName == 'th' || e.localName == 'thead',
  )) {
    return false;
  }
  if (table.attributes['role']?.trim() == 'presentation') return true;
  if (_ownDescendants(table).any((e) => e.localName == 'table')) return true;

  final rows = [
    for (final row in _ownDescendants(table))
      if (row.localName == 'tr')
        row.children.where((c) => c.localName == 'td').length,
  ];
  if (rows.isNotEmpty && rows.every((count) => count <= 1)) return true;

  // Word / WPS 的表：边框画在单元格的 CSS 上（`border-top:1pt solid windowtext`），表标签
  // 自己永远是 `border=0 cellspacing=0` —— 正好撞上下面「邮件模板」那条。Office 不用表格
  // 排版面（它有分栏和文本框），所以带 `mso-` 样式的表一律是数据（实测一张 3 列 9 行的
  // 检测结果表被拆成了 27 个独立段落）。
  if (_isOfficeTable(table)) return false;

  final border = table.attributes['border']?.trim();
  final spacing = table.attributes['cellspacing']?.trim();
  final padding = table.attributes['cellpadding']?.trim();
  return (border == null || border == '0') &&
      (spacing == '0' || padding == '0');
}

bool _isOfficeTable(Element table) {
  bool mso(Element e) => (e.attributes['style'] ?? '').contains('mso-');
  if (mso(table)) return true;
  return _ownDescendants(table).any(
    (e) => (e.localName == 'td' || e.localName == 'tr') && mso(e),
  );
}

/// [table] 自己那一层的后代：**遇到嵌套表格就停**，否则内层那张表的 `th`、行数
/// 都会被算到外层头上（拆错一层，整封信的结构就还是散的）。
Iterable<Element> _ownDescendants(Element table) {
  final out = <Element>[];
  void walk(Element parent) {
    for (final child in parent.children) {
      out.add(child);
      if (child.localName != 'table') walk(child);
    }
  }

  walk(table);
  return out;
}

/// 表格骨架（`thead/tbody/tfoot/tr`）拆掉、每个单元格变成一个 `div`。
///
/// 单元格给 `div` 而不是直接把孩子提上来：一格里常常有好几段（标题 + 缩略图 +
/// 摘要），提上来就都成了兄弟，谁跟谁是一组的信息就没了。嵌套在格子里的那张表
/// **原样保留** —— 它有没有资格当数据表格，由它自己那一轮判断说话。
///
/// `style` / `class` 必须跟着搬：排版表格常把字号直接写在 `<td>` 上（那封邮件的
/// 「热门资讯」「公告摘取」就是 `<td style="font-size:40px">` 里的裸文字），换壳时
/// 丢掉样式，后面的伪标题推断就再也看不出它们是标题。
Element _flattenTable(Element table) {
  final wrapper = Element.tag('div');

  void take(Element parent) {
    for (final node in parent.nodes.toList()) {
      node.remove();
      if (node is! Element) {
        wrapper.append(node);
        continue;
      }
      switch (node.localName) {
        case 'thead':
        case 'tbody':
        case 'tfoot':
        case 'tr':
          take(node);
        case 'td':
        case 'th':
          final cell = Element.tag('div');
          for (final name in const ['style', 'class']) {
            if (node.attributes[name] case final value?) {
              cell.attributes[name] = value;
            }
          }
          for (final child in node.nodes.toList()) {
            child.remove();
            cell.append(child);
          }
          wrapper.append(cell);
        case 'colgroup':
        case 'caption':
          // 列宽定义没有内容；caption 是表格标题，表格都没了它也无处可去。
          break;
        default:
          wrapper.append(node);
      }
    }
  }

  take(table);
  return wrapper;
}

/// 图片的真实地址常常**不在 `src` 上**，得在 `data-*` 被删掉之前搬过来
/// （SPEC §5.4(7)）。实测两种，成因不同，处理也不同：
///
/// 1. **懒加载**（微信公众号、知乎等）：`src` 是占位图，真地址在 `data-src` 一类
///    属性上。公众号那份样本里 34 张图有 27 张的 `src` 是
///    `data:image/svg+xml,…width='1px'…fill-opacity='0'` —— 一张 1×1 全透明 svg，
///    原先只挡了 `data:image/gif` 和「短得离谱」两种占位，这个漏了过去，于是那 27 张
///    图全变成了透明像素。
/// 2. **代理地址**（GitHub）：`src` 指向 `camo.githubusercontent.com/<sha>`，真地址在
///    `data-canonical-src`。代理图**能显示**，所以不能按「占位才换」处理；但代理链接
///    随仓库设置失效，而 canonical 就是这张图的正身，所以它**无条件优先**。
void _liftLazyImages(DocumentFragment fragment) {
  for (final img in fragment.querySelectorAll('img')) {
    if (_attr(img, 'data-canonical-src') case final canonical?) {
      img.attributes['src'] = canonical;
      continue;
    }
    final lazy = _lazySource(img);
    if (lazy == null) continue;
    if (_isPlaceholder(img.attributes['src']?.trim() ?? '')) {
      img.attributes['src'] = lazy;
    }
  }
}

/// 懒加载真地址可能挂在哪个属性上，按优先级。**跨站点的通用写法**，不是某一家的
/// 规则 —— 所以留在代码里而不是进 JSON。
const _lazySourceAttributes = [
  'data-src',
  'data-original',
  'data-actualsrc',
  'data-lazy-src',
];

String? _lazySource(Element img) {
  for (final name in _lazySourceAttributes) {
    if (_attr(img, name) case final value?) return value;
  }
  return null;
}

String? _attr(Element element, String name) {
  final value = element.attributes[name]?.trim();
  return value == null || value.isEmpty ? null : value;
}

/// 这个 `src` 是占位图吗。
///
/// `data:` URI 有两种：占位骨架（1px gif、透明 svg，都很短）和**真的内嵌图**
/// （base64 的 png/jpg，动辄几十 KB）。所以按长度分：短的当占位、长的当真图 ——
/// 把一张真内嵌图换成缩略图是更糟的结果。
bool _isPlaceholder(String src) {
  if (src.isEmpty) return true;
  if (src.startsWith('data:')) return src.length < _inlineImageMinLength;
  return src.length < 12;
}

const _inlineImageMinLength = 2048;


/// 块级标签：重组代码时它们的边界就是换行位置。
const _lineBreakingTags = {
  'div', 'p', 'li', 'tr', 'section', 'article', 'blockquote',
  'ol', 'ul', 'table', 'pre', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
};

/// 把被拆成一堆 `<div><span>` 的代码重组回围栏代码块（SPEC §5.4(4)）。
///
/// 顺序按 SPEC 原文：识别代码容器 → 剔除行号列 → 按行重组 → 保留语言标识。行号列
/// **先按 DOM 结构删掉**，`normalizeCode` 的规则 4 就不必再去赌「行首数字是行号还是
/// 代码」（SPEC §5.4(9) 明确要求这个先后）。
void _rebuildCodeBlocks(DocumentFragment fragment, SourceRules rules) {
  final container = rules.codeBlock.container;
  if (container == null) return;
  final matches = selectAll(fragment, container);
  // 只处理最外层：外壳和内层行容器常常命中同一个选择器，逐个重组会把内层先抽空。
  // 先取完再改也是必需的 —— 替换节点会动 DOM。
  for (final element in matches) {
    if (matches.any((other) => other != element && _contains(other, element))) {
      continue;
    }
    _rebuildCodeBlock(element, rules);
  }
}

bool _contains(Element ancestor, Element node) {
  for (var parent = node.parent; parent != null; parent = parent.parent) {
    if (parent == ancestor) return true;
  }
  return false;
}

/// 从 `class` 里认出代码块的语言 —— **一条通用规则，不分来源**（SPEC §5.4(9)）。
///
/// 「这块是什么语言」这件事，网页多半已经写在 `class` 上了，只是写法不统一：
/// - `<code class="language-bash">` —— CommonMark / Prism / highlight.js 的约定，
///   飞书导出的就是这个；
/// - 祖先容器上的 `class="highlight highlight-source-shell"` —— GitHub 的写法，
///   `pre` 和 `code` 自己身上什么都没有，所以必须往上找；
/// - `class="hljs objectivec"` —— highlight.js 直接把语言名裸放在 class 里；
/// - `brush: js;` —— 老 SyntaxHighlighter。
///
/// 这一步必须在 Sanitizer **之前**跑：`class` 会被白名单剥掉，语言只能先落成
/// `data-dunote-lang` 才活得到 AST（见 `markers.dart`）。已经有语言的块不动 ——
/// per-source 规则（`lang_attr` / `lang_text`）比猜 class 更可信，先跑先赢。
void markFenceLanguages(DocumentFragment fragment, SourceRules rules) {
  for (final pre in fragment.querySelectorAll('pre')) {
    final code = pre.querySelector('code');
    if (pre.attributes.containsKey(codeLanguageAttribute) ||
        (code?.attributes.containsKey(codeLanguageAttribute) ?? false)) {
      continue;
    }
    // 由近及远：`code` 上的最准，其次 `pre`，最后往上找几层容器。再远就不认了 ——
    // 页面级的 `class="language-en"`（自然语言）跟代码块没关系。
    final chain = <Element>[if (code != null) code, pre];
    for (var up = pre.parent, depth = 0; up != null && depth < 3; depth++) {
      chain.add(up);
      up = up.parent;
    }
    for (final node in chain) {
      final lang = _aliasLanguage(_classLanguage(node), rules.langAlias);
      if (lang != null) {
        (code ?? pre).attributes[codeLanguageAttribute] = lang;
        break;
      }
    }
  }
}

/// 语言标识只能是「字母数字 + `+#-.`」这几样：`c++`、`objective-c`、`f#` 都要过。
final _langToken = RegExp(r'^[a-z][a-z0-9+#.-]*$');

/// class 列表里挑出语言标识。带前缀的直接认；`hljs` 那种裸写法只在有 `hljs`
/// 这个兄弟 token 时才认 —— 否则 `class="shell"`（一个排版用的类名）也会被当语言。
String? _classLanguage(Element element) {
  final raw = element.attributes['class'];
  if (raw == null || raw.isEmpty) return null;
  final tokens = raw
      .toLowerCase()
      // SyntaxHighlighter 写成 `brush: js;`，冒号后面那个空格得先并掉，否则
      // `brush:` 自己成一个 token、语言落到下一个。
      .replaceAll(RegExp(r'brush:\s*'), 'brush:')
      .split(RegExp(r'[\s;]+'))
      .map((token) => token.trim())
      .where((token) => token.isNotEmpty)
      .toList();
  for (final token in tokens) {
    for (final prefix in _langClassPrefixes) {
      if (token.startsWith(prefix) && token.length > prefix.length) {
        return token;
      }
    }
  }
  if (!tokens.contains('hljs')) return null;
  for (final token in tokens) {
    if (token != 'hljs' && _langToken.hasMatch(token)) return token;
  }
  return null;
}

const _langClassPrefixes = [
  'language-',
  'lang-',
  'highlight-source-',
  'brush:',
];

void _rebuildCodeBlock(Element element, SourceRules rules) {
  final lineNumberCol = rules.codeBlock.lineNumberCol;
  if (lineNumberCol != null) {
    for (final column in selectAll(element, lineNumberCol).toList()) {
      column.remove();
    }
  }

  final langAttr = rules.codeBlock.langAttr;
  final rawLang = langAttr == null ? null : _findAttribute(element, langAttr);
  // 属性里没有语言时看顶栏文字（DeepSeek）。**读完必须把顶栏删掉**，否则
  // `bash` 会被当成代码的第一行拼进去。
  final lang = _aliasLanguage(
    rawLang ?? _takeLangText(element, rules.codeBlock.langText),
    rules.langAlias,
  );

  final code = _flattenLines(element);

  final pre = Element.tag('pre');
  final inner = Element.tag('code');
  if (lang != null) inner.attributes[codeLanguageAttribute] = lang;
  inner.append(Text(code));
  pre.append(inner);
  element.replaceWith(pre);
}

/// 取出顶栏文字当语言，并把顶栏整块删掉。没配这条规则时什么都不做。
String? _takeLangText(Element root, String? selector) {
  if (selector == null) return null;
  String? found;
  for (final node in selectAll(root, selector).toList()) {
    final text = node.text.trim();
    // 顶栏里可能还有「复制」这类按钮文字，所以只认单个词 —— 语言标识不含空白。
    if (found == null && text.isNotEmpty && !text.contains(RegExp(r'\s'))) {
      found = text;
    }
    node.remove();
  }
  return found;
}

/// 语言标识可能挂在容器本身，也可能挂在里面某个子节点上。
String? _findAttribute(Element root, String name) {
  final own = root.attributes[name]?.trim();
  if (own != null && own.isNotEmpty) return own;
  for (final descendant in root.querySelectorAll('*')) {
    final value = descendant.attributes[name]?.trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

/// 别名表优先于 `normalizeLanguage` 的内置表（SPEC §5.5 `code_normalize.lang_alias`）。
///
/// 在这里换而不是交给 `normalizeCode`：后者没有自定义别名表的入口，而
/// `data-dunote-lang` 是语言标识唯一能穿过 Sanitizer 的通道。
String? _aliasLanguage(String? raw, Map<String, String> alias) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  // 有些站点把语言写成 `language-python` / `lang-py`。
  final key = trimmed
      .toLowerCase()
      .replaceFirst(
        RegExp(r'^(language|lang|highlight-source|highlight|brush)[-:]'),
        '',
      );
  return alias[key] ?? key;
}

/// 按 DOM 结构还原换行。
///
/// `lastChar` 单独记着，而不是每次去看 `buffer.toString().endsWith('\n')` ——
/// 后者每判断一次就要把整块代码拼一遍，长代码块上是 O(n²)。
String _flattenLines(Element root) {
  final buffer = StringBuffer();
  var lastChar = '\n';

  void write(String text) {
    if (text.isEmpty) return;
    buffer.write(text);
    lastChar = text.substring(text.length - 1);
  }

  void newline() {
    if (lastChar != '\n') write('\n');
  }

  void walk(Node node) {
    if (node is Text) {
      // 代码里的换行本来就该保留；缩进空白同理，一个都不能压。
      write(node.data);
      return;
    }
    if (node is! Element) return;
    final tag = node.localName?.toLowerCase() ?? '';
    if (tag == 'br') {
      // `<br>` 是硬换行，即使前面已经是换行也要留下这一行空行。
      write('\n');
      return;
    }
    final breaks = _lineBreakingTags.contains(tag);
    if (breaks) newline();
    for (final child in node.nodes.toList()) {
      walk(child);
    }
    if (breaks) newline();
  }

  for (final child in root.nodes.toList()) {
    walk(child);
  }
  return buffer.toString();
}

/// 把缩进量落成 `data-dunote-indent`（SPEC §5.4(3)）。
///
/// 只认 `li` / `p`：飞书的伪缩进列表就长在这两种标签上，别的标签（表格单元格、
/// 引用块）的 `margin-left` 是排版留白，不是层级。
void _markIndent(DocumentFragment fragment, SourceRules rules) {
  if (rules.indent.isEmpty) return;
  for (final element in fragment.querySelectorAll('li, p')) {
    final level = _indentLevel(element, rules.indent);
    if (level != null && level > 0) {
      element.attributes[listIndentAttribute] = '$level';
    }
  }
}

int? _indentLevel(Element element, IndentRules rules) {
  // 平台直接给了层级就用它 —— 比按像素反推准。
  if (rules.attr case final attr?) {
    final raw = int.tryParse(element.attributes[attr]?.trim() ?? '');
    if (raw != null && raw >= 0) return raw;
  }
  final unit = rules.unitPx;
  if (unit == null) return null;
  final px = cssLengthPx(styleDeclaration(element, 'margin-left')) ??
      cssLengthPx(styleDeclaration(element, 'padding-left'));
  if (px == null) return null;
  // 向下取整：渲染器常给 23.98px 这种值，四舍五入会把 0 级抬成 1 级。
  return (px / unit).floor();
}

/// 按缩进层级重建真实嵌套树（SPEC §5.4(3)）。
///
/// 只在同一个列表内部做嵌套，**不合并相邻的兄弟列表** —— 那需要猜「这两个 `<ul>`
/// 本来是一个」，而飞书确实会输出连续的独立列表。
void _nestLists(DocumentFragment fragment) {
  for (final list in fragment.querySelectorAll('ul, ol')) {
    _nestList(list);
  }
}

void _nestList(Element list) {
  final items = [
    for (final child in list.children)
      if (child.localName == 'li') child,
  ];
  if (items.length < 2) return;

  final levels = <Element, int>{};
  for (final item in items) {
    levels[item] = int.tryParse(item.attributes[listIndentAttribute] ?? '') ?? 0;
  }
  final ranks = levels.values.toSet().toList()..sort();
  if (ranks.length < 2) return; // 全在同一层，不用动

  final lastAtDepth = <int, Element>{};
  var previousDepth = -1;
  for (final item in items) {
    var depth = ranks.indexOf(levels[item]!);
    // 禁止跳级：`0 → 2` 在 Markdown 里没有合法写法，压成 `0 → 1`。
    if (depth > previousDepth + 1) depth = previousDepth + 1;
    previousDepth = depth;

    if (depth > 0) {
      final parent = lastAtDepth[depth - 1];
      if (parent == null) {
        depth = 0;
        previousDepth = 0;
      } else {
        item.remove();
        _sublistOf(parent, list.localName!).append(item);
      }
    }
    lastAtDepth[depth] = item;
    lastAtDepth.removeWhere((key, _) => key > depth);
  }
}

/// 父 `li` 里的子列表：已有同类型的就续写，否则新建。
Element _sublistOf(Element parent, String tag) {
  final last = parent.children.isEmpty ? null : parent.children.last;
  if (last != null && last.localName == tag) return last;
  final sublist = Element.tag(tag);
  parent.append(sublist);
  return sublist;
}
