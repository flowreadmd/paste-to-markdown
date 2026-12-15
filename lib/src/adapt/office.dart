/// Word / WPS 复制出来的 HTML 的几处专属整理（任务：Office 来源适配）。
///
/// 这份 HTML 的毛病和网页不一样：样式全在 `mso-*` 的行内 CSS 里，结构标签（`<p class=MsoNormal>`）
/// 几乎不带语义。其中三件事不处理，进库后会直接看出问题：
///
/// 1. **图和字挤在一个段落里**（[splitBlockImages]）：Word 把「图 + 紧跟的小标题」写在同一个
///    `<p>` 里，转成 Markdown 就是 `![](a.jpg)1、查询缴费信息`，图被当成行内元素。
/// 2. **目录链接是死链**（[resolveBookmarkLinks]）：目录是 `<a href="#_Toc9824">`，而目标是标题
///    里的 `<a name="_Toc9824">`；净化会把 `name` 锚点删掉，链接于是点了没反应。这里在删之前
///    把它改写成 App 认的标题锚点（`#标题文字的 slug`）。
/// 3. **标题里多余的加粗**（[unwrapHeadingBold]）：标题样式本身就是粗的，Word 却还会再包一层
///    `<b>`，转出来是 `# 1 **绪论**`。
///
/// 前两件只在检测到 Office 来源时跑（[isOfficeHtml]）；第三件对所有来源都成立（标题里的
/// 整段加粗没有任何信息量），所以单独导出。
library;

import 'package:html/dom.dart';

import '../parse/inline_style.dart';

/// 是不是 Word / WPS 写出来的 HTML。
///
/// 看几个只有 Office 会写的记号；宁可漏判也不误判，漏判就是照原样走通用路径。
bool isOfficeHtml(String html) {
  // Excel / PowerPoint / OneNote 的 HTML 同样带 `urn:schemas-microsoft-com:office` 和 `mso-`
  // 样式，但它们的结构（单元格、幻灯片）不是 Word 的段落模型，下面这些还原一律不该碰
  // （复制一个带边框的 Excel 单元格不应变成引用块）。
  if (RegExp('ProgId\\s+content=["\']?(Excel|PowerPoint|OneNote)', caseSensitive: false).hasMatch(html) ||
      html.contains('urn:schemas-microsoft-com:office:excel') ||
      html.contains('urn:schemas-microsoft-com:office:powerpoint')) {
    return false;
  }
  if (html.contains('urn:schemas-microsoft-com:office:word')) return true;
  if (RegExp('ProgId\\s+content=["\']?Word', caseSensitive: false).hasMatch(html)) {
    return true;
  }
  // Word 专属的记号：`class=Mso…` 样式类，或只有 Word 的段落模型才有的 `mso-list` /
  // `mso-element` / `mso-spacerun`。只认 MsoNormal 的话，一份只有列表（MsoListParagraph）的
  // 选区认不出来；而泛泛的 `mso-` 前缀太宽（见上）。
  return RegExp('class=["\']?Mso[A-Za-z]').hasMatch(html) ||
      RegExp(r'[;"\s](mso-list|mso-element|mso-spacerun)\s*:').hasMatch(html);
}

/// 够大、算「一张图」而不是行内小图标的最小边长（px）。Word 会把图片的像素尺寸写在
/// `width` / `height` 属性上。
const _bigImageEdge = 120;

bool _isImage(Node node) => node is Element && node.localName == 'img';

bool _isBigImage(Node node) {
  if (node is! Element) return false;
  // `<span><img></span>` / `<a><img></a>` 里只有一张图，也算。
  if (node.localName != 'img') {
    if (node.localName != 'span' && node.localName != 'a') return false;
    if (node.text.trim().isNotEmpty) return false;
    final kids = node.children;
    return kids.length == 1 && _isBigImage(kids.single);
  }
  int? edge(String name) => int.tryParse(
    (node.attributes[name] ?? '').replaceAll(RegExp(r'[^0-9]'), ''),
  );
  return (edge('width') ?? 0) >= _bigImageEdge ||
      (edge('height') ?? 0) >= _bigImageEdge;
}

/// 这段内容算不算「有东西」：有可见文字，或者有图。纯空白、`<o:p>`、空锚点不算。
bool _hasContent(List<Node> nodes) {
  for (final node in nodes) {
    if (node is Text && node.text.trim().isNotEmpty) return true;
    if (node is Element && (_isImage(node) || node.text.trim().isNotEmpty)) {
      return true;
    }
    if (node is Element && node.querySelector('img') != null) return true;
  }
  return false;
}

/// 把「大图」从混着文字的段落里拆出来，各自成段。
///
/// 只拆**直接子节点**层的大图（含只裹着一张图的 `span` / `a`）。段落里只有一张图、没别的
/// 内容，原样不动。拆出来的每一段沿用原段落的 `class` / `style`，免得后面的标题推断丢掉
/// 字号信息。
void splitBlockImages(DocumentFragment fragment) {
  for (final paragraph in fragment.querySelectorAll('p').toList()) {
    final parent = paragraph.parentNode;
    if (parent == null) continue;
    final children = paragraph.nodes.toList();
    final bigCount = children.where(_isBigImage).length;
    if (bigCount == 0) continue;
    final others = [for (final n in children) if (!_isBigImage(n)) n];
    if (bigCount == 1 && !_hasContent(others)) continue;

    final groups = <List<Node>>[[]];
    for (final node in children) {
      if (_isBigImage(node)) {
        groups.add([node]);
        groups.add([]);
      } else {
        groups.last.add(node);
      }
    }
    for (final group in groups) {
      if (!_hasContent(group)) continue;
      final piece = Element.tag('p');
      for (final name in const ['class', 'style']) {
        final value = paragraph.attributes[name];
        if (value != null) piece.attributes[name] = value;
      }
      for (final node in group) {
        node.remove();
        piece.append(node);
      }
      parent.insertBefore(piece, paragraph);
    }
    paragraph.remove();
  }
}

/// Word 的「标题」样式（`class=MsoTitle`）整理成一级标题。
///
/// 论文里的「摘要 / Abstract / 目录 / 结论 / 参考文献 / 附录 / 致谢」用的都是这个样式，
/// 它们在文档里和章标题平级、也是目录里的条目。不处理的话只有被字号推断碰巧命中的
/// 几个会成标题（实测 8 个里「致谢」成了 `#`，其余是加粗段落），目录链接也因此指不到它们。
///
/// 必须在 `inferStructure` **之后**跑：推断可能已经给同一个段落打过别的层级，这里以 Word
/// 自己的样式为准。过长的（> 80 字）不是标题，是被误套了样式的正文，不动。
void markTitleParagraphs(DocumentFragment fragment) {
  for (final paragraph in fragment.querySelectorAll('p')) {
    final classes = (paragraph.attributes['class'] ?? '').split(RegExp(r'\s+'));
    if (!classes.contains('MsoTitle')) continue;
    final text = paragraph.text.trim();
    if (text.isEmpty || text.length > 80) continue;
    paragraph.attributes['data-dunote-heading'] = '1';
  }
}

/// 标题元素：真 `<h1-6>`，或者标题推断已经打上标记的段落。
bool _isHeading(Element element) =>
    RegExp(r'^h[1-6]$').hasMatch(element.localName ?? '') ||
    element.attributes.containsKey('data-dunote-heading');

/// 与 App 的 `anchorSlug`（`ui/viewer/note_ast.dart`）**同一口径**：小写、去掉标点、
/// 空白换成 `-`，汉字与其它文字类字符留着。两边必须一致，否则改写出来的锚点跳不到。
String headingSlug(String text) => text
    // 先做和 Sanitizer 一样的文本清理（不换行空格 → 空格、去零宽字符）：App 那边算 slug 用的是
    // 净化之后的标题文字，这里拿到的还是原始 DOM 文字，不先对齐的话 `\u00A0` 会被当标点删掉，
    // 少一个 `-`，链接就对不上标题了。
    .replaceAll('\u00A0', ' ')
    .replaceAll(RegExp('[\u200B\u200C\u200D\uFEFF]'), '')
    .toLowerCase()
    .trim()
    .replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '')
    .replaceAll(RegExp(r'\s+'), '-');

/// Word 自己生成的书签名（目录、交叉引用、脚注 / 尾注的往返跳转用）。这些锚点没有作者可读的名字，解析不了就
/// 只会是死链，可以放心退成纯文字。
final _generatedBookmark = RegExp(r'^_(Toc|Ref|Hlt|GoBack|ftn|edn)', caseSensitive: false);

/// 把 `<a href="#_TocNNN">` 改写成指向标题文字的锚点。
///
/// 找不到对应标题的 Word 书签链接（目标是一段普通正文，或书签压根不在了）退成纯文字：
/// 留着只会是点不动的蓝字。**不是 Word 书签名的 `#xxx` 链接不碰**（网页里的普通锚点）。
void resolveBookmarkLinks(DocumentFragment fragment) {
  final headingOf = <String, String>{};
  for (final anchor in fragment.querySelectorAll('a[name]')) {
    final name = anchor.attributes['name']!.trim();
    if (name.isEmpty || headingOf.containsKey(name)) continue;
    Element? up = anchor.parent;
    while (up != null && !_isHeading(up)) {
      up = up.parent;
    }
    if (up != null) headingOf[name] = up.text;
  }

  for (final link in fragment.querySelectorAll('a[href^="#"]').toList()) {
    var target = link.attributes['href']!.substring(1);
    try {
      target = Uri.decodeComponent(target);
    } on FormatException {
      // 解不开就按原样查。
    }
    target = target.trim();
    final heading = headingOf[target];
    if (heading != null) {
      final slug = headingSlug(heading);
      if (slug.isNotEmpty) {
        link.attributes['href'] = '#$slug';
        continue;
      }
    }
    if (_generatedBookmark.hasMatch(target)) {
      // 退成纯文字：把子节点提到链接所在的位置。
      final parent = link.parentNode;
      if (parent == null) continue;
      for (final child in link.nodes.toList()) {
        child.remove();
        parent.insertBefore(child, link);
      }
      link.remove();
    }
  }
}

/// 标题里的 `<b>` / `<strong>` 一律拆掉。标题本来就是粗的；半句加粗的标题没有信息量，
/// 留着只会在 Markdown 里变成 `# 1 **绪论**`。
void unwrapHeadingBold(DocumentFragment fragment) {
  for (final heading in fragment.querySelectorAll('*').where(_isHeading).toList()) {
    for (final bold in heading.querySelectorAll('b, strong').toList()) {
      final parent = bold.parentNode;
      if (parent == null) continue;
      for (final child in bold.nodes.toList()) {
        child.remove();
        parent.insertBefore(child, bold);
      }
      bold.remove();
    }
  }
}

/// 记下 Word / WPS 表格每个单元格**真正画出来的边**，落成 `data-dunote-borders`（见
/// `TableCellNode.borders`）。
///
/// Office 的表格边框全在单元格的 `border-top/right/bottom/left` 上；封面这类排版表把
/// 它们设成白色（`rgb(255,255,255)`）或 `none`，肉眼看不见。只认「有宽度、不是 none、
/// 不是白色」的边。单元格自己一个 `border-*` 声明都没有时，退到表标签的 `border` 属性：
/// 非 0 当整格有边。
void markTableBorders(DocumentFragment fragment) {
  for (final table in fragment.querySelectorAll('table')) {
    final tableBorder = (table.attributes['border'] ?? '0').trim();
    final tableHasBorder = tableBorder.isNotEmpty && tableBorder != '0';
    for (final cell in table.querySelectorAll('td, th')) {
      final declared = [
        for (final side in const ['top', 'bottom', 'left', 'right'])
          _sideBorder(cell, side),
      ];
      final String flags;
      if (declared.every((value) => value == null)) {
        flags = tableHasBorder ? 'tblr' : '-';
      } else {
        const letters = ['t', 'b', 'l', 'r'];
        final visible = [
          for (var i = 0; i < 4; i++)
            if (_isVisibleBorder(declared[i])) letters[i],
        ].join();
        flags = visible.isEmpty ? '-' : visible;
      }
      cell.attributes['data-dunote-borders'] = flags;
    }
  }
}

/// 某一边的 border 声明：`border-top` 优先，没有就用 `border` 简写。
String? _sideBorder(Element e, String side) =>
    styleDeclaration(e, 'border-$side') ?? styleDeclaration(e, 'border');

final _rgb = RegExp(r'rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)');

/// `1.0000pt solid rgb(255,255,255)` 这类值：看得见的边吗。
bool _isVisibleBorder(String? value) {
  if (value == null || value.isEmpty) return false;
  if (value.contains('none') || value.contains('hidden')) return false;
  final width = RegExp(r'(\d+(?:\.\d+)?)\s*(?:pt|px)').firstMatch(value);
  if (width != null && (double.tryParse(width.group(1)!) ?? 0) <= 0) return false;
  final rgb = _rgb.firstMatch(value);
  if (rgb != null && rgb.groups([1, 2, 3]).every((c) => c == '255')) return false;
  if (value.contains('white') || value.contains('#fff')) return false;
  return true;
}

// ---------------------------------------------------------------------------
// Word 的「Markdown 能表达的」结构：列表、代码、引用、分隔线、上下标、提示框。
//
// Word / WPS 复制出来的 HTML 里，这些东西全是**段落 + 样式**，没有 <ul> / <pre> /
// <blockquote>：列表是 `<p class=MsoListParagraph style="mso-list:l0 level1">` 里夹一个
// `mso-list:Ignore` 的符号 span；代码是等宽字体的普通段落；引用是 `MsoQuote` 样式。
// 不还原的话，进库后全是带着「·」「1.」字面量的平行段落（实测：三级项目符号列表整个压平）。
// ---------------------------------------------------------------------------

final _msoList = RegExp(r'mso-list:\s*(l\d+)\s+level(\d+)', caseSensitive: false);

bool _isListParagraph(Node node) =>
    node is Element &&
    node.localName == 'p' &&
    _msoList.hasMatch(node.attributes['style'] ?? '');

/// 标记（`1.` / `a)` / `（一）` / `一、`）→ 是不是有序列表。单独一个 `o` / `·` / `§` / `Ø`
/// （Word 的各级项目符号）没有标点，不算。
final _orderedMarker = RegExp(
  r'^[(（]?(?:[0-9０-９]+|[a-zA-Z]|[ivxlcdmIVXLCDM]+|[一二三四五六七八九十]+|'
  r'[가나다라마바사아자차카타파하]|[ア-ンあ-ん])[.)）、．]'
  // 带圈数字 ①~⑳（日文 / 中文文档里很常见）本身就是完整的序号，不需要标点。
  r'|^[\u2460-\u2473\u3251-\u325F\u32B1-\u32BF]',
);

/// 序号文字里的数字（`3.`、`３．`、`③`）；认不出返回 null。起始编号用。
int? _markerNumber(String marker) {
  final circled = marker.runes.isEmpty ? 0 : marker.runes.first;
  if (circled >= 0x2460 && circled <= 0x2473) return circled - 0x2460 + 1;
  final ascii = marker.replaceAllMapped(
    RegExp('[０-９]'),
    (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0xFF10 + 0x30),
  );
  return int.tryParse(RegExp(r'\d+').firstMatch(ascii)?.group(0) ?? '');
}

/// 取出并删掉段落开头的列表符号（`<span style='mso-list:Ignore'>`），返回它的文字。
String _takeListMarker(Element paragraph) {
  for (final span in paragraph.querySelectorAll('span')) {
    final style = (span.attributes['style'] ?? '').toLowerCase();
    if (!style.contains('mso-list') || !style.contains('ignore')) continue;
    final marker = span.text.replaceAll('\u00A0', ' ').trim();
    // 符号外面常再套一层只装它的 span（带字体 / 字号），一起删。
    Element target = span;
    while (target.parent != null &&
        target.parent != paragraph &&
        (target.parent!.localName == 'span' || target.parent!.localName == 'font') &&
        target.parent!.text.replaceAll('\u00A0', ' ').trim() == marker) {
      target = target.parent!;
    }
    target.remove();
    return marker;
  }
  return '';
}

/// 把 `mso-list` 段落还原成嵌套的 `<ul>` / `<ol>`。
///
/// 连续的列表段落成一组；层级看 `levelN`，有序 / 无序看符号文字，起始编号取自第一个数字
/// 符号。同一层级里列表 id（`l0`）变了、或有序 / 无序变了，就另起一个列表。标题上的
/// `mso-list`（多级编号标题）不是这里的事 —— 只认 `<p>`。
void convertOfficeLists(DocumentFragment fragment) {
  final containers = <Node>[fragment, ...fragment.querySelectorAll('*')];
  for (final container in containers) {
    var run = <Element>[];
    void flush() {
      if (run.isNotEmpty) _buildLists(run);
      run = <Element>[];
    }

    // 夹在两个列表段落之间的「缩进正文」是上一项的续段（Word 里按 Shift+Enter 之外的第二段）。
    // 先攒着，等到下一个列表段落出现才算数；没等到就还给正文，不吞。
    var pending = <Element>[];
    for (final node in container.nodes.toList()) {
      if (_isListParagraph(node)) {
        for (final p in pending) {
          _continuations[p] = run.last;
          run.add(p);
        }
        pending = <Element>[];
        run.add(node as Element);
      } else if ((node is Text && node.text.trim().isEmpty) || node is Comment) {
        continue; // 段落之间的空白 / 条件注释不打断列表
      } else if (run.isNotEmpty && _isIndentedParagraph(node)) {
        pending.add(node as Element);
      } else {
        pending = <Element>[];
        flush();
      }
    }
    flush();
  }
}

/// 续段 → 它所属的列表段落。
final _continuations = Expando<Element>('officeListContinuation');

/// 缩进的普通正文段落（`margin-left` >= 18pt）：不是列表、不是标题。
bool _isIndentedParagraph(Node node) {
  if (node is! Element || node.localName != 'p') return false;
  if (_isListParagraph(node)) return false;
  final left = cssLengthPx(styleDeclaration(node, 'margin-left'));
  return left != null && left >= 24;
}

void _buildLists(List<Element> run) {
  final anchor = run.first;
  final parent = anchor.parentNode;
  if (parent == null) return;

  final stack = <({int level, String id, bool ordered, Element list, Element? last})>[];
  Element? lastItemOf(Element list) => list.children.isEmpty ? null : list.children.last;
  final roots = <Element>[];

  for (final paragraph in run) {
    if (_continuations[paragraph] != null) {
      // 续段：挂在上一项里，作为它的另一个段落（`<li><p>…</p><p>…</p></li>` = 松散列表项）。
      final item = stack.last.list.children.last;
      if (item.children.every((c) => c.localName != 'p')) {
        final first = Element.tag('p');
        for (final child in item.nodes.toList()) {
          if (child is Element && (child.localName == 'ul' || child.localName == 'ol')) continue;
          child.remove();
          first.append(child);
        }
        item.insertBefore(first, item.nodes.isEmpty ? null : item.nodes.first);
      }
      paragraph.attributes.remove('style');
      item.append(paragraph.clone(true));
      continue;
    }
    final m = _msoList.firstMatch(paragraph.attributes['style']!)!;
    final id = m.group(1)!;
    final level = int.parse(m.group(2)!);
    final marker = _takeListMarker(paragraph);
    final ordered = _orderedMarker.hasMatch(marker);

    while (stack.isNotEmpty && stack.last.level > level) {
      stack.removeLast();
    }
    if (stack.isNotEmpty &&
        stack.last.level == level &&
        (stack.last.ordered != ordered || stack.last.id != id)) {
      stack.removeLast();
    }
    if (stack.isEmpty || stack.last.level < level) {
      final list = Element.tag(ordered ? 'ol' : 'ul');
      if (ordered) {
        final number = _markerNumber(marker);
        if (number != null && number != 1) list.attributes['start'] = '$number';
      }
      if (stack.isEmpty) {
        roots.add(list);
      } else {
        // 嵌套：挂在上一层最后一项里。
        (lastItemOf(stack.last.list) ?? stack.last.list).append(list);
      }
      stack.add((level: level, id: id, ordered: ordered, list: list, last: null));
    }
    final item = Element.tag('li');
    for (final child in paragraph.nodes.toList()) {
      child.remove();
      item.append(child);
    }
    stack.last.list.append(item);
  }

  for (final root in roots) {
    parent.insertBefore(root, anchor);
  }
  for (final paragraph in run) {
    paragraph.remove();
  }
}

// ---- 代码 ----------------------------------------------------------------

final _monoFont = RegExp(
  r'consolas|courier|menlo|monaco|lucida console|andale mono|source code|jetbrains|'
  r'fira (?:code|mono)|dejavu sans mono|monospace|等宽',
  caseSensitive: false,
);

String? _declaredFont(Element e) => styleDeclaration(e, 'font-family') ?? e.attributes['face'];

/// 这段文字的字体是不是等宽：取离它最近、声明了字体的祖先（到 [stop] 为止）。
bool _textIsMono(Text text, Element stop) {
  Node? at = text.parent;
  while (at is Element) {
    final font = _declaredFont(at);
    if (font != null) return _monoFont.hasMatch(font);
    if (at == stop) break;
    at = at.parent;
  }
  return false;
}

/// 整段文字都是等宽字体吗（至少要有一个非空白字）。
bool _paragraphIsMono(Element paragraph) {
  var any = false;
  bool walk(Node node) {
    for (final child in node.nodes) {
      if (child is Text) {
        if (child.text.trim().isEmpty) continue;
        any = true;
        if (!_textIsMono(child, paragraph)) return false;
      } else if (child is Element && !walk(child)) {
        return false;
      }
    }
    return true;
  }

  return walk(paragraph) && any;
}

String _codeText(Node node) {
  final out = StringBuffer();
  void walk(Node n) {
    if (n is Text) {
      out.write(n.text.replaceAll('\u00A0', ' '));
    } else if (n is Element) {
      if (n.localName == 'br') {
        out.write('\n');
      } else {
        n.nodes.forEach(walk);
      }
    }
  }

  walk(node);
  return out.toString().replaceAll(RegExp(r'[ \t]+$'), '');
}

/// 等宽字体的段落 → 代码块；段落里零星的等宽文字 → 行内代码。
///
/// **整篇文档本来就是等宽字体**（Courier New 排的公文、合同）时一律不动：那样每一段都会
/// 变成代码块。判据是等宽段落占全部非空段落的六成以上。
void convertMonospace(DocumentFragment fragment) {
  final paragraphs = _paragraphCandidates(fragment);
  if (paragraphs.isEmpty) return;
  final mono = paragraphs.where(_paragraphIsMono).toSet();
  // 「整篇等宽」的分母只数 `<p>`（有 `<p>` 时）：div 那一类是这次才纳入的候选，
  // 把「一行一 div」也算进分母会**改变老文档的结论** —— 实测一篇 6 段等宽 `<p>` 的
  // Courier 公文，只要混进 10 行普通 div（页眉页脚那种），等宽占比从 100% 掉到 37%，
  // 于是原本「一律不动」的公文被切出两个代码块。div 来源自另有闸（`_isCodeRun`：
  // 至少两行 + 整组带代码特征），不需要靠这个比例兜。
  // 整篇都是 div 的那种文档（`<p>` 一个都没有）仍按全量算，语义保持原样。
  final pOnly = paragraphs.where((e) => e.localName == 'p').toList();
  final basis = pOnly.isEmpty ? paragraphs : pOnly;
  final documentIsMono = basis.where(_paragraphIsMono).length * 5 > basis.length * 3 &&
      basis.length > 3;

  if (!documentIsMono) {
    // 连续的等宽段落（中间只隔空白）合成一个代码块。
    for (final container in <Node>[fragment, ...fragment.querySelectorAll('*')]) {
      var group = <Element>[];
      void flush() {
        if (group.isEmpty) return;
        final lines = [for (final line in group) _lineText(line)];
        if (!_isCodeRun(group, lines)) {
          // 认不上：原地留着（它还是一条普通段落），只是不并进代码块。
          group = <Element>[];
          return;
        }
        final pre = Element.tag('pre');
        final code = Element.tag('code')..text = lines.join('\n');
        pre.append(code);
        group.first.parentNode?.insertBefore(pre, group.first);
        for (final line in group) {
          line.remove();
        }
        group = <Element>[];
      }

      for (final node in container.nodes.toList()) {
        if (node is Element && mono.contains(node)) {
          group.add(node);
        } else if ((node is Text && node.text.trim().isEmpty) || node is Comment) {
          continue;
        } else {
          flush();
        }
      }
      flush();
    }
  }

  // 行内：剩下的段落里，最外层的等宽 span / font 换成 <code>。
  //
  // **只做 `<p>`**，不碰 div 行：一行一 div 的来源里等宽往往是整列数字或表格键名，
  // 逐个包成行内代码只会让正文更吵（判据见 [_paragraphCandidates]）。
  for (final paragraph in fragment.querySelectorAll('p')) {
    for (final e in paragraph.querySelectorAll('span, font').toList()) {
      final font = _declaredFont(e);
      if (font == null || !_monoFont.hasMatch(font)) continue;
      if (e.text.trim().isEmpty) continue;
      var nested = false;
      for (Element? up = e.parent; up != null && up != paragraph; up = up.parent) {
        final f = _declaredFont(up);
        if (f != null && _monoFont.hasMatch(f)) nested = true;
      }
      if (nested) continue;
      e.replaceWith(Element.tag('code')..text = _codeText(e));
    }
  }
}

/// 「一段」的候选：`<p>`，以及**只装行内内容**的块级壳（`div` 那一类）。
///
/// 后者的判据与 `sanitize/sanitizer.dart` 的 `_renameToParagraph` 是同一件事 —— 那边
/// 要等 adapter 跑完才把这类壳改名成 `<p>`，所以在本文件里它还叫 `div`。只认 `p` 的
/// 话，「一行一个 div」的文档（PDF 复制、WPS / Word 导出）**一个代码块都建不出来**：
/// 实测一份 6 页 PDF 复制进来，239 行 JSON 全退化成 239 个独立段落，`{` 都不成块。
List<Element> _paragraphCandidates(DocumentFragment fragment) {
  final out = <Element>[];
  for (final element
      in fragment.querySelectorAll('p,div,section,article,main,details,summary')) {
    if (element.text.trim().isEmpty) continue;
    if (element.localName != 'p' && _hasBlockChild(element)) continue;
    out.add(element);
  }
  return out;
}

/// 直接子节点里还有块级元素吗 —— 有就说明这层是容器，不是「一行文字」。
bool _hasBlockChild(Element element) => element.children.any(
      (child) =>
          _containerTags.contains(child.localName) ||
          _blockTags.contains(child.localName),
    );

/// 承担「容器」角色的壳（它们里面可能还装着别的段）。
const _containerTags = {
  'div', 'section', 'article', 'main', 'details', 'summary',
  'address', 'dl', 'dt', 'dd',
};

/// 白名单里的块级元素：出现在子节点里就说明这层不是一行文字。
const _blockTags = {
  'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
  'ul', 'ol', 'li', 'table', 'pre', 'blockquote', 'figure', 'hr',
};

/// 这一串等宽行该不该并成代码块。
///
/// `<p>` 是语义段落，单行等宽也认（Word 里就有一行 `npm install` 的代码块）。而**一行
/// 一个 `<div>`** 的来源（PDF 复制、排版被拍平）没有段落语义：那一列等宽常常只是表格的
/// 键名 —— 实测同一份 PDF 里 `schema` / `TENANT` / `NUMBER` / `400` 会各自变成一行高的
/// 代码块。所以这类行要求「至少两行」且「整组带代码特征」才收。
bool _isCodeRun(List<Element> group, List<String> lines) {
  if (!group.any((line) => line.localName != 'p')) return true;
  if (group.length < 2) return false;
  return _codeSignal.hasMatch(lines.join('\n'));
}

/// 代码特征：括号 / 分号 / 等号 / 引号 / 反引号 / `$ # @ \ |`，或 ASCII 的冒号、斜杠
/// **两侧都有字**（`a/b`、`key: value`）。
///
/// 两类误判都被它挡住：表格按键名排的那几行（`todo TENANT NUMBER`）一个特征都不占；
/// 正文里的中文标点是全角的（`：`、`／`），码位与 ASCII 不同，也不算。
final _codeSignal = RegExp(r'''[{}()\[\];=<>"`$#@\\|]|\S[:/]\S''');

/// 代码里的一行：`_codeText` 之后砍掉行尾换行。
///
/// 一行一 `<div>` 的 HTML 里，每行文字后面都跟着一个 `\n`（`<div><span>a\n</span></div>`）。
/// 不砍掉的话 `join('\n')` 会在代码块里塞进双倍空行 —— 这是这份样本里最显眼的一处。
String _lineText(Element line) => _codeText(line).replaceAll(RegExp(r'\n+$'), '');

// ---- 视觉行表格（PDF 复制）-------------------------------------------------

/// 页脚页码 `1 / 6`：上游把它粘到**翻页后第一行的行首**，字号 7.5pt Times-Roman
/// （正文 ≥10pt、等宽体 ≥8pt，都排除在外）。不摘掉的话它会变成 `### 1 / 62.1 请求`，
/// 甚至把一行纯等宽的 JSON 变成正文（`2 / 6{"scene": "miting", …`，连带 `[` 被转义）。
///
/// 只在「整篇没有 `<p>` / `<table>` / `<pre>`」的拍平文档里跑 —— 页码粘行是这类
/// 来源独有的毛病，正常文档里不会出现。
void dropPageFooters(DocumentFragment fragment) {
  if (fragment.querySelector('p, table, pre') != null) return;
  for (final span in fragment.querySelectorAll('span, font').toList()) {
    if (!_pageNumberOnly.hasMatch(span.text.trim())) continue;
    final size = cssLengthPx(styleDeclaration(span, 'font-size'));
    if (size == null || size > _pageFooterMaxPx) continue;
    final font = _declaredFont(span);
    // 等宽体那个字号的是表格键名（PDF 抽出来的 `schema` 之类），不是页码。
    if (font != null && _monoFont.hasMatch(font)) continue;
    final parent = span.parent;
    // 它可能是某行的结束符（自带 `\n`）：摘掉时要把换行补回去，否则这一行会和
    // 下一行并成一格 —— 那正好会伪造出一张两列表。
    final endsLine = span.text.endsWith('\n');
    span.remove();
    if (endsLine && parent != null) parent.append(Text('\n'));
    if (parent is Element &&
        parent.localName == 'div' &&
        parent.text.trim().isEmpty) {
      parent.remove();
    }
  }
}

/// 7.5pt ≈ 10px；留一点余量到 11.5px（约 8.6pt）。
const _pageFooterMaxPx = 11.5;

final _pageNumberOnly = RegExp(r'^\s*\d+\s*/\s*\d+\s*$');

/// 把「一行一 `<div>`、同一视觉行被切成多格」的来源还原成真正的 `<table>`。
///
/// **线索是行尾那个 `\n`。** 这类 HTML（WPS 把 PDF 文本层转成剪贴板时就是这一种）
/// 里每格是一个独立 `<div>`，但**只有视觉行的最后一格**的文本以 `\n` 结尾 ——
/// 也就是说「按尾随换行分组」得到的正好是视觉行，一行里的 div 就是这一行里的各格。
/// 之前判断「表格结构在上游就丢了」是错的：它只是被拆成了格子，行边界还在。
/// 实测两份 PDF 复制（6 页 9 张表、3 页 5 张表）全部按这条规则原样露出来，
/// 且正文没有一行被误认成表格。
///
/// 判据全部朝「宁可漏判」的方向收：
/// - 只在整篇**没有** `p` / `table` / `pre` 的拍平文档上跑（PDF 复制就是这一种）。
///   正常的 Word / WPS 文档有 `<p>`、网页有 `<p>` 或 `<table>`，一律不进。
/// - 连续 ≥2 个视觉行、列数 2..6（取表头行），且至少有一行真数据。
/// - 表头每格 ≤ 12 字、首列字长中位数 ≤ 24 字 —— 挡「双栏排版」：那种每行也是两格，
///   但两格都是整行长的句子，首列中位数 40 字往上。
/// - 夹在两个多格行之间的单格行 = 上一行最后一格的折行，并进去（不另起一行）。
void rebuildLineTables(DocumentFragment fragment) {
  if (fragment.querySelector('p, table, pre') != null) return;
  final lines = _visualLines(fragment);
  var i = 0;
  while (i < lines.length) {
    if (lines[i].length < 2) {
      i++;
      continue;
    }
    final run = <List<Element>>[];
    var j = i;
    while (j < lines.length) {
      if (lines[j].length >= 2) {
        run.add(lines[j]);
        j++;
      } else if (j + 1 < lines.length && lines[j + 1].length >= 2) {
        // 折行：下一行还是多格，说明这一行不是表格后面的正文。
        run.add(lines[j]);
        j++;
      } else {
        break;
      }
    }
    i = j;
    if (_looksLikeLineTable(run)) _emitLineTable(run);
  }
}

/// 按「尾随换行结束一行」把格子 `div` 归拢成视觉行。
List<List<Element>> _visualLines(DocumentFragment fragment) {
  final lines = <List<Element>>[];
  var current = <Element>[];
  for (final div in fragment.querySelectorAll('div')) {
    // 容器层（里面还套着段/div）不是一格，跳过。
    if (_hasBlockChild(div)) continue;
    current.add(div);
    if (div.text.endsWith('\n')) {
      lines.add(current);
      current = <Element>[];
    }
  }
  if (current.isNotEmpty) lines.add(current);
  return lines;
}

bool _looksLikeLineTable(List<List<Element>> run) {
  if (run.length < 2) return false;
  final columns = run.first.length;
  if (columns < 2 || columns > 6) return false;
  if (!run.skip(1).any((line) => line.length >= 2)) return false;
  final header = [for (final cell in run.first) _cellPlain(cell)];
  if (header.any((text) => text.isEmpty || text.length > 12)) return false;
  final widths = [
    for (final line in run.skip(1))
      if (line.length >= 2) _cellPlain(line.first).length,
  ]..sort();
  if (widths.isEmpty) return false;
  return widths[widths.length ~/ 2] <= 24;
}

/// 一格的字面文字：去掉粘在头上、属于页脚的 `1 / 6`，再 trim。
String _cellPlain(Element cell) => _pageNumberAt(cell.text) ?? cell.text.trim();

void _emitLineTable(List<List<Element>> run) {
  final columns = run.first.length;
  final anchor = run.first.first;
  final parent = anchor.parentNode;
  if (parent == null) return;

  final table = Element.tag('table')..attributes['border'] = '1';
  final body = Element.tag('tbody');
  table.append(body);

  var previous = <Element>[];
  for (final line in run) {
    if (line.length == 1 && previous.isNotEmpty) {
      // 折行：并进上一行最后一格，不加分隔符（CJK 折行处本来就没有空格）。
      _moveChildren(line.single, previous.last);
      continue;
    }
    final cells = [for (final div in line) _takeCell(div)];
    if (cells.length > columns) {
      for (final extra in cells.sublist(columns)) {
        _moveChildren(extra, cells[columns - 1]);
      }
      cells.removeRange(columns, cells.length);
    }
    while (cells.length < columns) {
      // 视觉行里少了一格（PDF 里两列挨得太近、没被切开）：补空，别把后面的格子挤位。
      cells.add(Element.tag('td'));
    }
    final row = Element.tag('tr')..nodes.addAll(cells);
    body.append(row);
    previous = cells;
  }

  parent.insertBefore(table, anchor);
  for (final line in run) {
    for (final div in line) {
      div.remove();
    }
  }
}

/// 把一个 `div` 的子树搬进一个空 `<td>`，顺手砍掉行尾那个 `\n` 与页脚页码。
Element _takeCell(Element div) {
  final cell = Element.tag('td');
  _moveChildren(div, cell);
  _stripTrailingNewlines(cell);
  _stripPageNumber(cell);
  return cell;
}

void _moveChildren(Element from, Element to) {
  for (final node in from.nodes.toList()) {
    node.remove();
    to.append(node);
  }
}

/// 砍掉格子末尾的换行（含后面可能的空格）—— 那是视觉行的结束符，不是内容。
void _stripTrailingNewlines(Element cell) {
  while (true) {
    final last = _lastTextNode(cell);
    if (last == null) return;
    final trimmed = last.text.replaceFirst(RegExp(r'[ \t]*\n+[ \t]*$'), '');
    if (trimmed == last.text) return;
    last.text = trimmed;
    if (trimmed.isNotEmpty) return;
    last.remove();
  }
}

Text? _lastTextNode(Node node) {
  for (final child in node.nodes.reversed) {
    if (child is Text) return child;
    if (child is Element) {
      final found = _lastTextNode(child);
      if (found != null) return found;
    }
  }
  return null;
}

/// 页脚 `1 / 6` 会被上游粘到翻页后第一行的行首（同一格子里，字号更小）。
/// 这里只在**它后面还有内容**时剥掉；整格就是个页码时原样留着。
final _pageNumber = RegExp(r'^\s*\d+\s*/\s*\d+\s*');

String? _pageNumberAt(String text) {
  final match = _pageNumber.firstMatch(text);
  if (match == null) return null;
  final rest = text.substring(match.end).trim();
  return rest.isEmpty ? null : rest;
}

void _stripPageNumber(Element cell) {
  final text = cell.text;
  final match = _pageNumber.firstMatch(text);
  if (match == null) return;
  if (text.substring(match.end).trim().isEmpty) return;
  var remaining = match.end;
  void eat(Node node) {
    if (remaining <= 0) return;
    if (node is Text) {
      final cut = remaining < node.text.length ? remaining : node.text.length;
      node.text = node.text.substring(cut);
      remaining -= cut;
      return;
    }
    if (node is! Element) return;
    for (final child in node.nodes.toList()) {
      if (remaining <= 0) break;
      eat(child);
    }
    if (node.text.isEmpty) node.remove();
  }

  for (final child in cell.nodes.toList()) {
    if (remaining <= 0) break;
    eat(child);
  }
}

// ---- 引用 / 分隔线 / 提示框 -------------------------------------------------

/// `MsoQuote` / `MsoIntenseQuote` 样式的段落 → 引用块；相邻的并成一块。
void convertQuoteParagraphs(DocumentFragment fragment) {
  for (final paragraph in fragment.querySelectorAll('p').toList()) {
    final classes = (paragraph.attributes['class'] ?? '').split(RegExp(r'\s+'));
    if (!classes.contains('MsoQuote') && !classes.contains('MsoIntenseQuote')) continue;
    final parent = paragraph.parentNode;
    if (parent == null) continue;
    var previous = paragraph.previousElementSibling;
    if (previous != null && previous.localName == 'blockquote') {
      paragraph.remove();
      previous.append(paragraph);
      continue;
    }
    final quote = Element.tag('blockquote');
    paragraph.replaceWith(quote);
    quote.append(paragraph);
  }
}

/// Word 里输入 `---` 回车会得到一个**带下边框的空段落** —— 还原成分隔线。
void convertRuleParagraphs(DocumentFragment fragment) {
  for (final paragraph in fragment.querySelectorAll('p').toList()) {
    if (paragraph.text.replaceAll('\u00A0', ' ').trim().isNotEmpty) continue;
    if (paragraph.querySelector('img') != null) continue;
    if (paragraph.parent?.localName == 'td' || paragraph.parent?.localName == 'th') continue;
    final visible = _isVisibleBorder(_sideBorder(paragraph, 'bottom')) ||
        _isVisibleBorder(_sideBorder(paragraph, 'top'));
    if (visible) paragraph.replaceWith(Element.tag('hr'));
  }
}

/// 单格带边框 / 底色的表 = Word 用来做提示框的写法 → 引用块。必须在
/// `unwrapLayoutTables` **之前**跑，否则「每行只有一格」的判据会把它当排版表拆平。
void convertCalloutTables(DocumentFragment fragment) {
  for (final table in fragment.querySelectorAll('table').toList()) {
    final cells = table.querySelectorAll('td, th');
    if (cells.length != 1) continue;
    final cell = cells.single;
    if (cell.querySelector('table') != null) continue;
    // 必须是 Word 写的单元格（里面的段落带 `MsoXxx` 样式类）：Excel / PowerPoint 的 HTML 也带
    // `mso-` 样式，复制一个带边框的单元格不该变成引用块。
    if (!_hasMsoClass(cell)) continue;
    final bordered = const ['top', 'bottom', 'left', 'right']
        .any((side) => _isVisibleBorder(_sideBorder(cell, side)));
    final shading = styleDeclaration(cell, 'background') ?? styleDeclaration(cell, 'background-color');
    final shaded = shading != null && !_isWhiteOrNone(shading);
    if (!bordered && !shaded) continue;
    final quote = Element.tag('blockquote');
    for (final child in cell.nodes.toList()) {
      child.remove();
      quote.append(child);
    }
    table.replaceWith(quote);
  }
}

bool _hasMsoClass(Element root) => root
    .querySelectorAll('[class]')
    .any((e) => (e.attributes['class'] ?? '').split(RegExp(r'\s+')).any((c) => c.startsWith('Mso')));

bool _isWhiteOrNone(String value) {
  if (value.contains('none') || value.contains('transparent') || value.contains('white')) {
    return true;
  }
  final rgb = _rgb.firstMatch(value);
  return rgb != null && rgb.groups([1, 2, 3]).every((c) => c == '255');
}

// ---- 上下标 ------------------------------------------------------------------

const _superscripts = {
  '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', '5': '⁵', '6': '⁶', '7': '⁷',
  '8': '⁸', '9': '⁹', '+': '⁺', '-': '⁻', '−': '⁻', '=': '⁼', '(': '⁽', ')': '⁾',
  'n': 'ⁿ', 'i': 'ⁱ',
};
const _subscripts = {
  '0': '₀', '1': '₁', '2': '₂', '3': '₃', '4': '₄', '5': '₅', '6': '₆', '7': '₇',
  '8': '₈', '9': '₉', '+': '₊', '-': '₋', '−': '₋', '=': '₌', '(': '₍', ')': '₎',
  'a': 'ₐ', 'e': 'ₑ', 'o': 'ₒ', 'x': 'ₓ', 'h': 'ₕ', 'k': 'ₖ', 'l': 'ₗ', 'm': 'ₘ',
  'n': 'ₙ', 'p': 'ₚ', 's': 'ₛ', 't': 'ₜ',
};

/// 上标 / 下标 → Unicode 上下标字符（`x²`、`H₂O`）。Markdown 没有上下标语法，而 Sanitizer
/// 会把 `<sup>` 拆成平文字（`x2`、`H2O`，读起来是另一个意思）。**整段都能映射才换**：
/// 脚注 / 引用里的 `[1]` 有方括号，没有对应字符，原样不动（不会变成半截上标）。
void convertSubSup(DocumentFragment fragment) {
  for (final e in fragment.querySelectorAll('sup, sub').toList()) {
    final table = e.localName == 'sup' ? _superscripts : _subscripts;
    final text = e.text.replaceAll('\u00A0', ' ').trim();
    if (text.isEmpty) continue;
    final mapped = StringBuffer();
    var ok = true;
    for (final unit in text.split('')) {
      final out = table[unit];
      if (out == null) {
        ok = false;
        break;
      }
      mapped.write(out);
    }
    if (ok) e.replaceWith(Text(mapped.toString()));
  }
}

// ---- 脚注 ---------------------------------------------------------------------

/// 行内标记用的私有区字符：解析器没有脚注节点，而 `[^1]` 直接写进文字会被 emitter 转义成
/// `\[\^1\]`。先用这对不会被转义的哨兵占位，emitter 出完 Markdown 之后再换回来
/// （[restoreOfficeMarkers]）。
const _open = '\uE000';
const _close = '\uE001';

/// Word 脚注 / 尾注 → GFM 脚注（`[^1]` + `[^1]: 内容`）。
///
/// 引用是 `<a href="#_ftn1" name="_ftnref1"><sup>[1]</sup></a>`，内容在
/// `<div style='mso-element:footnote' id=ftn1>` 里（带一个回跳链接）。**引用和内容两头都
/// 找得到才转**，缺一头就保持原样（后面的书签规则会把死链退成纯文字）。
void convertFootnotes(DocumentFragment fragment) {
  final definitions = <String, Element>{};
  for (final div in fragment.querySelectorAll('div')) {
    final style = (div.attributes['style'] ?? '').toLowerCase();
    final isNote = style.contains('mso-element:footnote') || style.contains('mso-element:endnote');
    if (!isNote || style.contains('-list') || style.contains('separator')) continue;
    final label = RegExp(r'(\d+)').firstMatch(div.attributes['id'] ?? '')?.group(1);
    if (label != null) definitions.putIfAbsent(label, () => div);
  }
  if (definitions.isEmpty) return;

  // 引用：只转有内容的。
  final used = <String>{};
  for (final a in fragment.querySelectorAll('a[href^="#_ftn"], a[href^="#_edn"]').toList()) {
    final href = a.attributes['href']!;
    if (href.contains('ref')) continue; // 回跳链接（在内容里）另外处理
    final label = RegExp(r'(\d+)').firstMatch(href)?.group(1);
    if (label == null || !definitions.containsKey(label)) continue;
    a.replaceWith(Text('$_open^$label$_close'));
    used.add(label);
  }

  // 内容：去掉回跳链接，变成一个以哨兵开头的段落（emitter 出来后换成 `[^N]: `）。
  for (final entry in definitions.entries) {
    final div = entry.value;
    final parent = div.parentNode;
    if (!used.contains(entry.key) || parent == null) {
      continue;
    }
    for (final back in div.querySelectorAll('a[href^="#_ftnref"], a[href^="#_ednref"]').toList()) {
      back.remove();
    }
    final paragraph = Element.tag('p')..append(Text('$_open:${entry.key}$_close'));
    var first = true;
    for (final p in div.querySelectorAll('p')) {
      if (!first) paragraph.append(Text(' '));
      first = false;
      for (final child in p.nodes.toList()) {
        child.remove();
        paragraph.append(child);
      }
    }
    div.replaceWith(paragraph);
  }
  // 容器（footnote-list）里已经搬空，去掉。
  for (final div in fragment.querySelectorAll('div').toList()) {
    final style = (div.attributes['style'] ?? '').toLowerCase();
    if (style.contains('mso-element:footnote-list') || style.contains('mso-element:endnote-list')) {
      final parent = div.parentNode;
      if (parent == null) continue;
      for (final child in div.nodes.toList()) {
        child.remove();
        parent.insertBefore(child, div);
      }
      div.remove();
    }
  }
}

/// emitter 出完 Markdown 之后，把 [convertFootnotes] 留的哨兵换成 GFM 脚注语法。
String restoreOfficeMarkers(String markdown) {
  if (!markdown.contains(_open)) return markdown;
  return markdown
      .replaceAllMapped(RegExp('$_open:(\\d+)$_close ?'), (m) => '[^${m.group(1)}]: ')
      .replaceAllMapped(RegExp('$_open\\^(\\d+)$_close'), (m) => '[^${m.group(1)}]');
}
