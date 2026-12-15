/// 图片地址改写（配合 SPEC §5.4(7) 的本地化）。
///
/// 为什么不在 app 层直接替换 Markdown 字符串：`emitMarkdown` 输出时会对 URL 里的
/// 空格、括号做转义，落到正文里的形态和 [ImageNode.src] 不是同一个串，字符串替换
/// 会漏掉一部分、也可能误伤正文里恰好同名的普通文本。所以本地化后回到 AST 改
/// [ImageNode.src]，再整篇重新 emit。
///
/// 纯函数、无 IO：下载与写盘在 app 层，这里只认一张 `原地址 → 新地址` 表。
library;

import '../ast/nodes.dart';

/// 按 [mapping] 替换全文的图片地址，返回新的 [DocumentNode]。
///
/// 表里没有的地址原样保留 —— 下载失败的图片要继续指向外链，不能变成死链
/// （SPEC §5.4(7)：允许部分成功）。[mapping] 为空时直接返回原对象，省掉整棵树的重建。
DocumentNode rewriteImageSources(
  DocumentNode document,
  Map<String, String> mapping,
) {
  if (mapping.isEmpty) return document;
  return DocumentNode(_blocks(document.blocks, mapping));
}

List<BlockNode> _blocks(List<BlockNode> nodes, Map<String, String> mapping) {
  return nodes
      .map((node) => _block(node, mapping))
      .toList(growable: false);
}

BlockNode _block(BlockNode node, Map<String, String> mapping) {
  switch (node) {
    case ImageNode():
      return _image(node, mapping);
    case HeadingNode(:final level, :final inlines, :final inferred):
      return HeadingNode(
        level: level,
        inlines: _inlines(inlines, mapping),
        inferred: inferred,
      );
    case ParagraphNode(:final inlines):
      return ParagraphNode(_inlines(inlines, mapping));
    case QuoteNode(:final children):
      return QuoteNode(_blocks(children, mapping));
    case ListNode(:final ordered, :final items, :final start):
      return ListNode(
        ordered: ordered,
        start: start,
        items: items
            .map((item) => ListItemNode(
                  children: _blocks(item.children, mapping),
                  checked: item.checked,
                ))
            .toList(growable: false),
      );
    case TableNode(:final rows, :final headerRowCount, :final rawHtml):
      return TableNode(
        headerRowCount: headerRowCount,
        rawHtml: rawHtml,
        rows: rows
            .map((row) => TableRowNode(row.cells
                .map((cell) => TableCellNode(
                      inlines: _inlines(cell.inlines, mapping),
                      colspan: cell.colspan,
                      rowspan: cell.rowspan,
                      isHeader: cell.isHeader,
                    ))
                .toList(growable: false)))
            .toList(growable: false),
      );
    // 代码块、公式、分隔线、mermaid 里没有图片地址，原样返回即可。
    default:
      return node;
  }
}

List<InlineNode> _inlines(List<InlineNode> nodes, Map<String, String> mapping) {
  return nodes.map((node) {
    switch (node) {
      case ImageNode():
        return _image(node, mapping);
      case StrongNode(:final children):
        return StrongNode(_inlines(children, mapping));
      case EmphasisNode(:final children):
        return EmphasisNode(_inlines(children, mapping));
      case StrikeNode(:final children):
        return StrikeNode(_inlines(children, mapping));
      case LinkNode(:final href, :final children):
        return LinkNode(href: href, children: _inlines(children, mapping));
      default:
        return node;
    }
  }).toList(growable: false);
}

ImageNode _image(ImageNode node, Map<String, String> mapping) {
  final replacement = mapping[node.src];
  return replacement == null
      ? node
      : ImageNode(src: replacement, alt: node.alt);
}

/// [rewriteImageSources] 的字符串版：纯文本直通路径没有 AST，只能在 Markdown 源码上
/// 换地址。这里替换的是**用户复制来的原串**（不是 `emitMarkdown` 转义过的产物），
/// 所以按整条地址精确 `replaceAll` 是可靠的 —— 与 AST 版那条「不许改字符串」的告诫
/// 不冲突，那条针对的是 emit 产物。
///
/// 只对 `data:` 这类自带字节、必然唯一的长地址用：把整条 data URI 换成相对路径。
/// 长地址先替换（短地址不会是长地址的前缀，但排序一下更稳）。
String rewriteMarkdownImageSources(
  String markdown,
  Map<String, String> mapping,
) {
  if (mapping.isEmpty) return markdown;
  final entries = mapping.entries.toList(growable: false)
    ..sort((a, b) => b.key.length.compareTo(a.key.length));
  var out = markdown;
  for (final entry in entries) {
    out = out.replaceAll(entry.key, entry.value);
  }
  return out;
}

/// 与 [rewriteMarkdownImageSources] 一样按 [mapping] 换地址，但**只认 `![alt](url)`
/// 图片语法里的 url**，正文里恰好同串的普通链接 / 裸文本不动。
///
/// 为什么需要它：data URI 唯一且长，整条 `replaceAll` 不会误伤；但 `http(s)` 外链
/// 常被同一篇正文当普通链接或可见文本再写一遍（「来源：https://…」），整条替换会把
/// 那几处也改成图片相对路径。剪贴板纯文本粘贴开始本地化外链后（2026-11-24）走这条。
/// 结尾的 `)` 不在匹配里、自然保留；地址里的裸空格 / 括号按 Markdown 转义，不在此列。
final _markdownImageUrl = RegExp(r'(!\[[^\]]*\]\(\s*)([^\s()]+)');

String rewriteMarkdownImageSourcesInSyntax(
  String markdown,
  Map<String, String> mapping,
) {
  if (mapping.isEmpty) return markdown;
  return markdown.replaceAllMapped(_markdownImageUrl, (m) {
    final replacement = mapping[m.group(2)!];
    return replacement == null ? m.group(0)! : '${m.group(1)}$replacement';
  });
}
