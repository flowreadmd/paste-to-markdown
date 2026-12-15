/// 清洗后的 HTML → 统一 AST（SPEC §13 任务 3）。
///
/// 输入必须是 `sanitizeHtml` 的产物：这里假设标签集已经收敛到白名单、属性只剩
/// 白名单属性与 `data-dunote-*` 标记，所以不再做安全判断。反过来说，凡是需要
/// `class` / `style` / MathML 才能得出的结论（公式、推断标题、代码语言、列表层级）
/// 都已经在 Sanitizer 之前落成 `data-dunote-*`，这里只负责读。
///
/// 一个贯穿全文的取舍：**遇到读不懂的结构就降级，不丢内容**。未识别的行内标签
/// 递归取其子节点，块级容器里的裸文字兜进段落，`<a>` 丢了 href 就退化成纯文字。
library;

import 'package:html/dom.dart';

import '../ast/nodes.dart';
import '../normalize/code_normalizer.dart';
import '../sanitize/markers.dart';

/// 把清洗后的 [fragment] 构建成 [DocumentNode]。
///
/// [maths] 是 `MathExtractor` 抽出的公式列表，元素顺序与 `data-dunote-math` 的
/// 下标一一对应。
///
/// [tabWidth] 是代码块里 Tab 展开成几个空格，来自来源规则的
/// `code_normalize.tab_width`（SPEC §5.5）。注意 `normalizeCode` 优先信语言缩进表，
/// 所以这个值只在语言表给不出宽度时才生效 —— 现有表里没有这种语言，因此它目前是
/// 「规则说了算」的通路，而不是实际改变输出的开关。
DocumentNode buildDocument(
  DocumentFragment fragment, {
  List<MathNode> maths = const [],
  int tabWidth = 4,
}) =>
    DocumentNode(_Builder(maths, tabWidth).blocks(fragment.nodes));

class _Builder {
  _Builder(this.maths, this.tabWidth);

  final List<MathNode> maths;
  final int tabWidth;

  /// 把一串同级节点变成块序列。
  ///
  /// 块级元素之间夹的裸行内内容（飞书、网页正文里非常常见）先攒进 [pending]，
  /// 碰到下一个块级元素时再收成一个段落 —— 不这么做这些文字会直接消失。
  List<BlockNode> blocks(List<Node> nodes) {
    final out = <BlockNode>[];
    final pending = <InlineNode>[];

    void flush() {
      // 这里也要合一次同类强调壳：pending 是**一个节点一个节点**攒起来的
      // （下面那句 `_inlines([node])`），每次只看一个 strong，看不到它的邻居。
      final trimmed = _trimInlines(_mergeWrappers(pending));
      pending.clear();
      if (trimmed.isEmpty) return;
      // 判「这一段是不是就是图片」之前先把硬换行剥掉：编辑器常在图片后面留一个
      // `<br>`（ima 那篇 3 处如此），留着它「全是图片」就判不成立，两张图又会黏回
      // 一行 —— 而黏在一行的图走的是行内渲染，尺寸被压、点也点不开。
      final media = [
        for (final node in trimmed)
          if (node is! LineBreakNode) node,
      ];
      // 独立成段的图片与公式走块级：Markdown 里它们本来就该自己占一段。
      if (media.length == 1) {
        final only = media.first;
        if (only is ImageNode || only is MathNode) {
          out.add(only as BlockNode);
          return;
        }
      }
      // 连着好几张裸 `<img>`（截图列表最常见）：**各自成块**。攒成一个段落就是
      // `![](a)![](b)![](c)` 挤在一行 —— 实测 ima 那篇的配图全是这样黏起来的，
      // 渲染出来几张图横着挤，Markdown 源码也读不出「这是几张图」。
      if (media.length > 1 && media.every((node) => node is ImageNode)) {
        out.addAll(media.cast<BlockNode>());
        return;
      }
      out.add(ParagraphNode(trimmed));
    }

    for (final node in nodes) {
      if (node is Element) {
        final block = _block(node, node.localName ?? '');
        if (block != null) {
          flush();
          out.addAll(block);
          continue;
        }
      }
      pending.addAll(_inlines([node]));
    }
    flush();
    return out;
  }

  /// 返回 null 表示这个标签不是块级，交回 [blocks] 当行内处理。
  List<BlockNode>? _block(Element element, String tag) {
    switch (tag) {
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
        final inlines = _headingInlines(_inlineChildren(element));
        // 空标题整块丢掉：编辑器爱在段间留 `<h2></h2>` 当占位（ima 那篇留了两个），
        // 照搬就是正文里凭空多两行 `## `，大纲上也多两个点不到的空条目。
        if (inlines.isEmpty) return const [];
        return [HeadingNode(level: int.parse(tag.substring(1)), inlines: inlines)];
      case 'p':
        return _paragraph(element);
      case 'blockquote':
        // adapter 把 callout 的类型落在 [calloutTypeAttribute] 上（F2.18）；没有就是普通引用。
        final alertType = element.attributes[calloutTypeAttribute]?.trim();
        return [
          QuoteNode(
            blocks(element.nodes),
            alertType: alertType == null || alertType.isEmpty ? null : alertType,
          ),
        ];
      case 'ul':
        return [_list(element, ordered: false)];
      case 'ol':
        return [_list(element, ordered: true)];
      case 'pre':
        return [_code(element)];
      case 'table':
        return [_table(element)];
      case 'hr':
        return [const ThematicBreakNode()];
      case 'figure':
        return blocks(element.nodes);
      case 'figcaption':
        // 图注没有对应的 Markdown 语法，退化成紧跟其后的普通段落。
        return [ParagraphNode(_inlineChildren(element))];
      // 通用容器：HTML 里它们是块级，这里也必须当块级。
      //
      // 原先它们落到 `default` 当行内处理，于是**块边界在递归里丢了**：一个装着
      // 三个 `<div>` 的容器（排版表格拆开之后就是这个形状）会被收成一个段落，
      // 标题、缩略图、摘要黏成一行。实测那封 QQ 邮箱的邮件里，导航条的 4 个图标
      // 和 4 个文字标签就是这样挤成一行的，图标跟文字的对应关系直接没了。
      case 'div':
      case 'section':
      case 'article':
      case 'main':
      case 'header':
      case 'footer':
        return blocks(element.nodes);
      default:
        return null;
    }
  }

  List<BlockNode> _paragraph(Element element) {
    final level = int.tryParse(element.attributes[inferredHeadingAttribute] ?? '');
    if (level != null && level >= 1 && level <= 6) {
      final inlines = _headingInlines(_inlineChildren(element));
      if (inlines.isEmpty) return const [];
      return [HeadingNode(level: level, inlines: inlines, inferred: true)];
    }
    // 直接交给 blocks()：段落里只有行内内容时它收成一个段落，混进了块级
    // 元素（拆壳后很常见）时它按块拆开，空段落返回空列表被自然丢掉。
    return blocks(element.nodes);
  }

  /// 标题内容的共同处理：两端空白剪掉，整段加粗的壳拆掉。
  ///
  /// 「整段加粗」本来就是「这是标题」的信号，升级之后再留个 `**` 就成了 `# **标题**`。
  /// 真 `<h2><strong>…</strong></h2>` 也一样（ima 的每个标题都长这样），所以这段逻辑
  /// 不能只挂在推断出来的标题上。
  List<InlineNode> _headingInlines(List<InlineNode> raw) {
    final inlines = _trimInlines(raw);
    if (inlines.length == 1 && inlines.first is StrongNode) {
      return _trimInlines((inlines.first as StrongNode).children);
    }
    return inlines;
  }

  ListNode _list(Element element, {required bool ordered}) {
    final items = <ListItemNode>[];
    for (final child in element.children) {
      // `<ul><li>甲</li><ul><li>乙</li></ul></ul>`：嵌套列表直接挂在列表下、不在 `<li>` 里。
      // 这不是合法 HTML，但浏览器会照单全收，macOS 的 textutil（Word → HTML）、不少编辑器也这么
      // 写。只认 `li` 的话整个子列表静默丢失 —— 并进上一项里。
      if (child.localName == 'ul' || child.localName == 'ol') {
        final nested = _list(child, ordered: child.localName == 'ol');
        if (items.isEmpty) {
          items.add(ListItemNode(children: [nested]));
        } else {
          final previous = items.removeLast();
          items.add(ListItemNode(
            children: [...previous.children, nested],
            checked: previous.checked,
          ));
        }
        continue;
      }
      if (child.localName != 'li') continue;
      final parsed = _taskPrefix(blocks(child.nodes));
      items.add(ListItemNode(children: parsed.children, checked: parsed.checked));
    }
    final start = int.tryParse(element.attributes['start'] ?? '');
    return ListNode(
      ordered: ordered,
      items: items,
      start: start != null && start > 0 ? start : 1,
    );
  }

  /// 任务列表识别。
  ///
  /// `<input type="checkbox">` 不在白名单里、被 Sanitizer 拆掉了，所以唯一还活着的
  /// 信号是首段开头的那个字符。命中就连同它一起剥掉，否则复选框会在正文里重复一遍。
  ({List<BlockNode> children, bool? checked}) _taskPrefix(
    List<BlockNode> children,
  ) {
    if (children.isEmpty) return (children: children, checked: null);
    final first = children.first;
    if (first is! ParagraphNode || first.inlines.isEmpty) {
      return (children: children, checked: null);
    }
    final head = first.inlines.first;
    if (head is! TextNode) return (children: children, checked: null);

    final match = _taskMarker.firstMatch(head.text);
    if (match == null) return (children: children, checked: null);
    final marker = match.group(1)!;
    final checked = marker == '[x]' ||
        marker == '[X]' ||
        marker == '☑' ||
        marker == '✅' ||
        marker == '✔';

    final rest = head.text.substring(match.end);
    final inlines = <InlineNode>[
      if (rest.isNotEmpty) TextNode(rest),
      ...first.inlines.skip(1),
    ];
    return (
      children: [
        if (inlines.isNotEmpty) ParagraphNode(inlines),
        ...children.skip(1),
      ],
      checked: checked,
    );
  }

  BlockNode _code(Element element) {
    Element? inner;
    for (final child in element.children) {
      if (child.localName == 'code') {
        inner = child;
        break;
      }
    }
    final hint = element.attributes[codeLanguageAttribute] ??
        inner?.attributes[codeLanguageAttribute];
    // 取 pre 的全部后代文字：高亮器会把每个 token 包成一个标签，逐节点拼会漏掉空白。
    final result = normalizeCode(element.text, langHint: hint, tabWidth: tabWidth);
    // mermaid 只在拿到源码时才成图（SPEC §5.4(6)）—— 这里正好是有源码的那条路。
    if (result.language == 'mermaid') return MermaidNode(result.code);
    return CodeBlockNode(code: result.code, language: result.language);
  }

  TableNode _table(Element element) {
    final rows = <TableRowNode>[];
    final headerFlags = <bool>[];

    void addRow(Element tr, {required bool inHead}) {
      final cells = <TableCellNode>[];
      for (final cell in tr.children) {
        final tag = cell.localName;
        if (tag != 'td' && tag != 'th') continue;
        cells.add(TableCellNode(
          inlines: _trimInlines(_inlineChildren(cell)),
          colspan: _span(cell.attributes['colspan']),
          rowspan: _span(cell.attributes['rowspan']),
          isHeader: tag == 'th',
          borders: cell.attributes['data-dunote-borders'],
        ));
      }
      if (cells.isEmpty) return;
      rows.add(TableRowNode(cells));
      headerFlags.add(inHead || cells.every((c) => c.isHeader));
    }

    void walk(Element parent, {required bool inHead}) {
      for (final child in parent.children) {
        switch (child.localName) {
          case 'thead':
            walk(child, inHead: true);
          case 'tbody':
          case 'tfoot':
            walk(child, inHead: false);
          case 'tr':
            addRow(child, inHead: inHead);
        }
      }
    }

    walk(element, inHead: false);

    // 只认**开头连续**的表头行：Markdown 只有一行分隔线，表中间冒出来的 th 行
    // 当普通行更安全（否则整张表会从那里被劈开）。
    var headerRowCount = 0;
    while (headerRowCount < headerFlags.length && headerFlags[headerRowCount]) {
      headerRowCount++;
    }
    // 一个 `th` 都没有、也没有 `thead`：**把第一行当表头**。
    //
    // 如流（ku）的表格全是 `td`，表头只有视觉样式；此前会走 emitter 的「补一行空
    // 表头」兜底 —— 真表头掉进正文第一行，表格顶上还多一行空格子（实测）。
    // 要求至少两行：只有一行的表提上去就没正文了，那种情况留给原来的兜底。
    if (headerRowCount == 0 && rows.length >= 2) headerRowCount = 1;
    return TableNode(
      rows: rows,
      headerRowCount: headerRowCount,
      rawHtml: element.outerHtml,
    );
  }

  List<InlineNode> _inlineChildren(Element element) => _inlines(element.nodes);

  List<InlineNode> _inlines(List<Node> nodes) {
    final out = <InlineNode>[];
    for (final node in nodes) {
      if (node is Text) {
        final text = _collapse(node.text);
        if (text.isNotEmpty) out.add(TextNode(text));
        continue;
      }
      if (node is! Element) continue;

      // 公式标记可能落在任何标签上，先认标记再认标签。
      final math = _math(node);
      if (math != null) {
        out.add(math);
        continue;
      }

      switch (node.localName) {
        case 'strong':
        case 'b':
          out.addAll(_wrap(node, StrongNode.new));
        case 'em':
        case 'i':
          out.addAll(_wrap(node, EmphasisNode.new));
        case 'del':
        case 's':
          out.addAll(_wrap(node, StrikeNode.new));
        case 'br':
          out.add(const LineBreakNode());
        case 'a':
          out.addAll(_anchor(node));
        case 'img':
          final src = node.attributes['src'] ?? '';
          if (src.isNotEmpty) {
            out.add(ImageNode(
              src: src,
              alt: node.attributes['alt'] ?? '',
              title: node.attributes['title'] ?? '',
            ));
          }
        case 'code':
          out.add(CodeSpanNode(node.text));
        case 'p':
        case 'blockquote':
        case 'li':
          // 块级元素出现在行内位置（表格单元格里最常见）：只能退化成硬换行。
          // **空块不补换行**：如流（ku）在每个单元格尾巴上挂一个空的
          // `div.mp-paragraph-block-selection`（编辑器的选区壳），照旧补的话每一格
          // 都会多出一个 `<br>`（实测那篇 10 张表、137 个格子，格格如此）。
          final block = _inlineChildren(node);
          if (block.isNotEmpty) {
            if (out.isNotEmpty) out.add(const LineBreakNode());
            out.addAll(block);
          }
        default:
          out.addAll(_inlineChildren(node));
      }
    }
    return _mergeWrappers(out);
  }

  /// `<a>` 的三种退化。
  ///
  /// ① href 被 Sanitizer 判危丢掉了：留文字，不留空链接。
  /// ② 链接里什么都没有：整个丢掉。GitHub 的 README 里每个标题旁边挂一个隐形的锚点
  ///    链接（`<a class="anchor" href="#…">` 里只有一个被清洗掉的 svg），照搬就是 9 行
  ///    `[](https://github.com/…)` —— 点不动、读不懂，纯噪声。
  /// ③ 链接里只有一张图，而且链接指向的就是这张图本身：折叠成图片。GitHub 的徽章、
  ///    截图都是这个形状（`[![](img)](img)`），套一层只是让源码更难读。
  List<InlineNode> _anchor(Element element) {
    final href = element.attributes['href'] ?? '';
    final children = _trimInlines(_inlineChildren(element));
    if (href.isEmpty) return children;
    if (children.isEmpty) return const [];
    if (children.length == 1 &&
        children.first is ImageNode &&
        (children.first as ImageNode).src == href) {
      return children;
    }
    return [LinkNode(href: href, children: children)];
  }

  /// 相邻的同类强调壳合并成一个。
  ///
  /// 公众号/Word 常把一个词拆成两个 `<strong>`（`<strong>第二</strong><strong>条
  /// </strong>`，多半是编辑器里分两次加粗留下的）。逐个输出就是 `**第二****条**`，
  /// 而 CommonMark 的「定界符长度和是三的倍数就不配对」规则恰好禁止这种匹配 ——
  /// 星号原样落进正文，读者看到的是 `第二****条`（实测）。
  ///
  /// 只合并**紧邻**的两个：中间隔了空格或任何别的节点，说明本来就是两处独立强调。
  List<InlineNode> _mergeWrappers(List<InlineNode> nodes) {
    final out = <InlineNode>[];
    for (final node in nodes) {
      final merged = out.isEmpty ? null : _merged(out.last, node);
      if (merged == null) {
        out.add(node);
        continue;
      }
      out[out.length - 1] = merged;
    }
    return out;
  }

  InlineNode? _merged(InlineNode previous, InlineNode node) => switch (previous) {
        StrongNode(children: final left) when node is StrongNode =>
          StrongNode([...left, ...node.children]),
        EmphasisNode(children: final left) when node is EmphasisNode =>
          EmphasisNode([...left, ...node.children]),
        StrikeNode(children: final left) when node is StrikeNode =>
          StrikeNode([...left, ...node.children]),
        _ => null,
      };

  MathNode? _math(Element element) {
    final index = int.tryParse(element.attributes[mathMarkerAttribute] ?? '');
    if (index == null || index < 0 || index >= maths.length) return null;
    return maths[index];
  }

  /// 强调壳里的首尾空格必须挪到壳外面。
  ///
  /// `** 粗 **` 在 CommonMark 里根本不是强调（左右定界符规则），照搬会把星号写进
  /// 正文。turndown 的做法一样。
  List<InlineNode> _wrap(
    Element element,
    InlineNode Function(List<InlineNode>) build,
  ) {
    var children = _inlineChildren(element);
    var leading = false;
    var trailing = false;

    final first = children.isEmpty ? null : children.first;
    if (first is TextNode) {
      final trimmed = first.text.trimLeft();
      if (trimmed.length != first.text.length) {
        leading = true;
        children = [
          if (trimmed.isNotEmpty) TextNode(trimmed),
          ...children.skip(1),
        ];
      }
    }
    final last = children.isEmpty ? null : children.last;
    if (last is TextNode) {
      final trimmed = last.text.trimRight();
      if (trimmed.length != last.text.length) {
        trailing = true;
        children = [
          ...children.take(children.length - 1),
          if (trimmed.isNotEmpty) TextNode(trimmed),
        ];
      }
    }

    if (children.isEmpty) {
      return leading || trailing ? const [TextNode(' ')] : const [];
    }
    return [
      if (leading) const TextNode(' '),
      _collapseSame(build(children)),
      if (trailing) const TextNode(' '),
    ];
  }

  /// 同一种强调套自己时压成一层。
  ///
  /// 如流（ku）的粗体是 `<b style="font-weight:bold"><span><strong>文字</strong>
  /// </span></b>` —— 两层各出一对星号，落到 Markdown 里就是 `****文字****`（实测，
  /// 那篇 37 处加粗全是这个样子）。CommonMark 会把它读成「强调套强调」，渲染出来
  /// 仍是粗体，所以不至于漏星号，但源码难看、`⌘C` 复制出去也带着四个星号；更要紧的是
  /// 一旦内外层的空白落点不同（见上面的首尾空格规则），外层就可能配不上对，星号直接
  /// 掉进正文。
  ///
  /// 只看「唯一的孩子且同类」：`**粗 *斜* 粗**` 这种真嵌套不该动。内层在递归里已经
  /// 压过一遍，所以查一层就够。
  InlineNode _collapseSame(InlineNode node) {
    final children = switch (node) {
      StrongNode(children: final list) => list,
      EmphasisNode(children: final list) => list,
      StrikeNode(children: final list) => list,
      _ => null,
    };
    if (children == null || children.length != 1) return node;
    final only = children.first;
    return only.runtimeType == node.runtimeType ? only : node;
  }

  /// HTML 的空白语义：连续空白（含换行）等价于一个空格。
  String _collapse(String raw) => raw.replaceAll(_whitespaceRun, ' ');

  /// 段落/单元格两端的空白不是内容 —— 缩进美化的 HTML 里全是这种文本节点。
  List<InlineNode> _trimInlines(List<InlineNode> nodes) {
    final out = List<InlineNode>.of(nodes);
    while (out.isNotEmpty) {
      final first = out.first;
      if (first is! TextNode) break;
      final trimmed = first.text.trimLeft();
      if (trimmed.isEmpty) {
        out.removeAt(0);
        continue;
      }
      out[0] = TextNode(trimmed);
      break;
    }
    while (out.isNotEmpty) {
      final last = out.last;
      if (last is! TextNode) break;
      final trimmed = last.text.trimRight();
      if (trimmed.isEmpty) {
        out.removeLast();
        continue;
      }
      out[out.length - 1] = TextNode(trimmed);
      break;
    }
    // 只剩硬换行：这不是内容，是排版残渣。
    if (out.every((node) => node is LineBreakNode)) return const [];
    return out;
  }
}

/// 颠倒的 colspan/rowspan 会让矩阵展开爆内存，上界卡在 1000。
int _span(String? raw) {
  final value = int.tryParse(raw?.trim() ?? '');
  if (value == null || value < 1) return 1;
  return value > 1000 ? 1000 : value;
}

final _whitespaceRun = RegExp(r'[ \t\r\n\f]+');

/// 任务列表前缀：Markdown 的 `[ ]` / `[x]`，以及各家复选框转出来的符号。
final _taskMarker = RegExp(r'^(\[[ xX]\]|☐|☑|✅|✔|□|■)[ \t]*');
