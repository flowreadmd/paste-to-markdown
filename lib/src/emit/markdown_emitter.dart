/// 统一 AST → Markdown（SPEC §13 任务 5）。
///
/// 落盘的唯一格式是 Markdown（SPEC §5.1），所以这里是「只写一次、必须对」的一层：
/// 输出既要能被别的编辑器打开，又要能被自己重新解析回等价的 AST。因此
/// 转义策略参照 turndown —— 宁可多一个反斜杠，也不能让正文里的 `*`、`_`、`[`
/// 在下一次阅读时变成语法。唯一的例外是中文正文里的 `_`：turndown 无条件转义，
/// 对中日韩文本会满屏 `\_`，而 CommonMark 的 intraword 规则本来就不会让词中的
/// `_` 生效，所以这里只在词边界转义。
library;

import '../ast/nodes.dart';

/// 表格纵向合并的延续格位怎么写（SPEC §5.4(1)：「补 ↑ 或留空（可配置）」）。
class MarkdownEmitOptions {
  const MarkdownEmitOptions({
    this.verticalMergeMarker = '',
    this.bulletMarker = '-',
  });

  /// 被 rowspan 覆盖的格位填什么。默认留空 —— 复制到别处不会多出噪声字符。
  final String verticalMergeMarker;

  /// 无序列表符号。`-` 比 `*` 更不容易和强调语法混淆。
  final String bulletMarker;
}

/// 把 [doc] 渲染成 Markdown 文本，以单个换行结尾。
String emitMarkdown(
  DocumentNode doc, {
  MarkdownEmitOptions options = const MarkdownEmitOptions(),
}) =>
    _Emitter(options).document(doc);

class _Emitter {
  _Emitter(this.options);

  final MarkdownEmitOptions options;

  String document(DocumentNode doc) {
    final parts = <String>[];
    for (final b in doc.blocks) {
      final text = block(b);
      // 空段落不该在文件里留下空行痕迹。
      if (text.trim().isEmpty) continue;
      parts.add(text);
    }
    if (parts.isEmpty) return '';
    return '${parts.join('\n\n')}\n';
  }

  String block(BlockNode node) => switch (node) {
        HeadingNode() => '${'#' * node.level.clamp(1, 6)} ${inlines(node.inlines)}',
        ParagraphNode() => inlines(node.inlines, atLineStart: true),
        QuoteNode() => _quote(node),
        ListNode() => _list(node),
        CodeBlockNode() => _fence(node.code, node.language ?? ''),
        ThematicBreakNode() => '---',
        MermaidNode() => _fence(node.source, 'mermaid'),
        MathNode() => _math(node),
        ImageNode() => _image(node),
        TableNode() => _table(node),
      };

  /// 引用：每一行都要带 `> `，空行写成 `>`，否则引用块会在空行处断成两个。
  /// 提示块（callout）另在首行加 GitHub 口径的大写标记 `> [!TYPE]`。
  String _quote(QuoteNode node) {
    final inner = node.children.map(block).join('\n\n');
    final body = inner
        .split('\n')
        .map((line) => line.isEmpty ? '>' : '> $line')
        .join('\n');
    if (node.alertType == null) return body;
    final marker = '> [!${node.alertType!.toUpperCase()}]';
    return body.isEmpty ? marker : '$marker\n$body';
  }

  String _list(ListNode node) {
    final lines = <String>[];
    for (var i = 0; i < node.items.length; i++) {
      final item = node.items[i];
      final bullet =
          node.ordered ? '${node.start + i}. ' : '${options.bulletMarker} ';
      final marker = switch (item.checked) {
        null => bullet,
        true => '$bullet[x] ',
        false => '$bullet[ ] ',
      };
      final body = _itemBody(item.children);
      // 续行按 marker 宽度缩进，嵌套列表才会被认成子层级而不是新段落。
      final pad = ' ' * marker.length;
      final rendered = body.split('\n');
      for (var l = 0; l < rendered.length; l++) {
        if (l == 0) {
          lines.add('$marker${rendered[l]}');
        } else {
          lines.add(rendered[l].isEmpty ? '' : '$pad${rendered[l]}');
        }
      }
    }
    return lines.join('\n');
  }

  /// 列表项内部的块拼接。
  ///
  /// 子列表**紧贴**父项，中间不留空行：留了空行整个列表在 CommonMark 里就变成
  /// loose list，渲染时每一项都被包进 `<p>`，行距凭空多出来一截。其余块之间照常
  /// 空一行（段落、代码块紧贴会被认成续行）。
  String _itemBody(List<BlockNode> children) {
    final buffer = StringBuffer();
    for (var i = 0; i < children.length; i++) {
      if (i > 0) buffer.write(children[i] is ListNode ? '\n' : '\n\n');
      buffer.write(block(children[i]));
    }
    return buffer.toString();
  }

  /// 围栏长度按内容里最长的反引号串 +1（CommonMark 要求），否则代码里的
  /// ```` ``` ```` 会提前把块关掉。
  String _fence(String body, String info) {
    var longest = 0;
    var run = 0;
    for (final unit in body.codeUnits) {
      if (unit == 0x60) {
        run++;
        if (run > longest) longest = run;
      } else {
        run = 0;
      }
    }
    final fence = '`' * (longest >= 3 ? longest + 1 : 3);
    return '$fence$info\n$body\n$fence';
  }

  String _math(MathNode node) =>
      node.isBlock ? '\$\$\n${node.tex}\n\$\$' : '\$${node.tex}\$';

  /// 图片。title 原样带回 `![alt](src "title")` 的第三段 —— 下游把并排图片行的标记
  /// 存在那里。title 里的 `"` 转义掉，否则写出来的 Markdown 自己就断了。
  String _image(ImageNode node) {
    final url = _escapeUrl(node.src);
    final title = node.title.trim();
    final suffix = title.isEmpty ? '' : ' "${title.replaceAll('"', r'\"')}"';
    return '![${_escapeLinkText(node.alt)}]($url$suffix)';
  }

  /// 表格：按矩阵展开。Markdown 只支持一行表头，多出来的表头行降级成普通行
  /// （内容不丢，`TableNode.isLossy` 已经会让 UI 提示可查看原始表格）。
  String _table(TableNode node) {
    final grid = node.toGrid();
    if (grid.isEmpty || grid.first.isEmpty) return '';
    final width = grid.first.length;

    String renderRow(List<TableGridSlot> row) {
      final cells = row.map((slot) => slot.isOrigin
          ? _cellText(slot.cell)
          : _cellEscape(options.verticalMergeMarker));
      return '| ${cells.join(' | ')} |';
    }

    final separator = '| ${List.filled(width, '---').join(' | ')} |';
    final lines = <String>[];
    if (node.headerRowCount <= 0) {
      // 没有表头也得补一行空表头，不然整块不会被识别成表格。
      lines.add('| ${List.filled(width, '').join(' | ')} |');
      lines.add(separator);
      lines.addAll(grid.map(renderRow));
    } else {
      lines.add(renderRow(grid.first));
      lines.add(separator);
      lines.addAll(grid.skip(1).map(renderRow));
    }
    return lines.join('\n');
  }

  /// 单元格里不能有真换行，硬换行只能退化成 `<br>`。
  String _cellText(TableCellNode cell) =>
      _cellEscape(inlines(cell.inlines).replaceAll('\n', '<br>'));

  String _cellEscape(String text) => text.replaceAll('|', r'\|');

  // -------------------------------------------------------------- 行内

  /// [atLineStart] 决定第一段文字是否套用行首规则。行首规则必须知道上下文：
  /// 段落开头的 `#` 是标题，得转义；`**粗**# 号` 里的 `#` 不在行首，转义就是噪声。
  /// 硬换行之后重新回到行首。
  String inlines(List<InlineNode> nodes, {bool atLineStart = false}) {
    final buffer = StringBuffer();
    var lineStart = atLineStart;
    for (final node in nodes) {
      final piece = node is TextNode
          ? _escapeText(node.text, atLineStart: lineStart)
          : inline(node);
      if (piece.isEmpty) continue;
      buffer.write(piece);
      lineStart = piece.endsWith('\n');
    }
    return buffer.toString();
  }

  String inline(InlineNode node) => switch (node) {
        TextNode() => _escapeText(node.text),
        StrongNode() => '**${inlines(node.children)}**',
        EmphasisNode() => '*${inlines(node.children)}*',
        StrikeNode() => '~~${inlines(node.children)}~~',
        CodeSpanNode() => _codeSpan(node.code),
        LinkNode() => '[${inlines(node.children)}](${_escapeUrl(node.href)})',
        LineBreakNode() => '  \n',
        MathNode() => _math(node),
        ImageNode() => _image(node),
      };

  /// 行内代码：同样按内容里最长的反引号串加宽定界符；内容以反引号开头/结尾时
  /// 要补空格，否则定界符会被吃掉。
  String _codeSpan(String code) {
    var longest = 0;
    var run = 0;
    for (final unit in code.codeUnits) {
      if (unit == 0x60) {
        run++;
        if (run > longest) longest = run;
      } else {
        run = 0;
      }
    }
    final ticks = '`' * (longest + 1);
    final pad = code.startsWith('`') || code.endsWith('`') ? ' ' : '';
    return '$ticks$pad$code$pad$ticks';
  }

  // -------------------------------------------------------------- 转义

  /// 正文转义。字符级规则全串生效，行首规则只作用于真正处于行首的那些行。
  String _escapeText(String text, {bool atLineStart = false}) {
    if (text.isEmpty) return text;
    final lines = _escapeChars(text).split('\n');
    for (var i = 0; i < lines.length; i++) {
      if (i == 0 && !atLineStart) continue;
      lines[i] = _escapeLineStart(lines[i]);
    }
    return lines.join('\n');
  }

  /// 链接/图片描述位：只做字符级转义，行首规则在这里没有意义。
  String _escapeLinkText(String text) => _escapeChars(text);

  String _escapeChars(String text) {
    final out = text
        .replaceAll(r'\', r'\\')
        .replaceAll('`', r'\`')
        .replaceAll('*', r'\*')
        .replaceAll('[', r'\[')
        .replaceAll(']', r'\]');
    return _escapeUnderscores(out);
  }

  String _escapeLineStart(String line) {
    var out = line;
    out = out.replaceFirstMapped(_headingStart, (m) => '\\${m[1]}${m[2]}');
    out = out.replaceFirstMapped(_bulletStart, (m) => '\\${m[1]}${m[2]}');
    out = out.replaceFirstMapped(_orderedStart, (m) => '${m[1]}\\${m[2]}${m[3]}');
    out = out.replaceFirstMapped(_setextStart, (m) => '\\${m[1]}');
    if (out.startsWith('>')) out = '\\$out';
    if (out.startsWith('~~~')) out = '\\$out';
    return out;
  }

  /// `_` 只在词边界转义。词中间的 `_`（含中日韩文本）按 CommonMark 的
  /// intraword 规则本来就不构成强调，无条件加反斜杠只会污染正文。
  String _escapeUnderscores(String text) {
    if (!text.contains('_')) return text;
    return text.replaceAllMapped(_underscore, (m) {
      final source = m.input;
      final prev = m.start == 0 ? null : source.codeUnitAt(m.start - 1);
      final next = m.end < source.length ? source.codeUnitAt(m.end) : null;
      return _isWordEdge(prev) || _isWordEdge(next) ? r'\_' : '_';
    });
  }

  /// 转义 URL：`<` `>` 和空格必须编码，圆括号用反斜杠转义 —— 不然
  /// `](...)` 会在第一个 `)` 处提前收尾。
  String _escapeUrl(String url) => url
      .replaceAll('<', '%3C')
      .replaceAll('>', '%3E')
      .replaceAll(' ', '%20')
      .replaceAll('(', r'\(')
      .replaceAll(')', r'\)');
}

final _headingStart = RegExp(r'^(#{1,6})([ \t]|$)');
final _bulletStart = RegExp(r'^([-+])([ \t]|$)');
final _orderedStart = RegExp(r'^(\d{1,9})([.)])([ \t]|$)');
final _setextStart = RegExp(r'^(=+)$');
final _underscore = RegExp('_');

/// 词边界判定：串首/串尾、空白、ASCII 标点都算边界。汉字与字母数字不算。
bool _isWordEdge(int? unit) {
  if (unit == null) return true;
  if (unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D) return true;
  return (unit >= 0x21 && unit <= 0x2F) ||
      (unit >= 0x3A && unit <= 0x40) ||
      (unit >= 0x5B && unit <= 0x60) ||
      (unit >= 0x7B && unit <= 0x7E);
}
