/// 标题层级归一（SPEC §5.4(2)）。
///
/// 复制过来的片段几乎从不从 `<h1>` 起头：页面的 `<h1>` 是站点标题，留在正文区外面，
/// 所以剪贴板里拿到的是「整篇最浅一级是 h2 / h3」。实测如流（ku）那篇长文**全篇
/// 都是 `<h3>`** —— 落到 Markdown 就是整篇根在 `###`，大纲全挤在第三层、`⌘C` 出去
/// 贴到别处也接不上上下文。
///
/// 做法只有一条：整体平移，让最浅的那级变成 h1。**不压缩层级差**（h1/h3/h5 不会被
/// 挤成 h1/h2/h3）—— 那是在猜作者的意图，而平移只是换了个起点，相对关系一点没动。
library;

import '../ast/nodes.dart';

/// 把 [document] 的标题整体抬到以 h1 起头。已经有 h1 时原样返回。
///
/// 只看**顶层**标题：引用块、列表项里的标题是被包着的局部结构，拿它去定义整篇的
/// 起点会把正常文档也抬歪；平移时它们跟着同一个位移走，免得内外错层。
DocumentNode liftHeadingLevels(DocumentNode document) {
  var shallowest = 7;
  for (final block in document.blocks) {
    if (block is HeadingNode && block.level < shallowest) {
      shallowest = block.level;
    }
  }
  if (shallowest > 6 || shallowest == 1) return document;

  final shift = shallowest - 1;
  return DocumentNode(_shiftBlocks(document.blocks, shift));
}

List<BlockNode> _shiftBlocks(List<BlockNode> blocks, int shift) => [
      for (final block in blocks) _shiftBlock(block, shift),
    ];

BlockNode _shiftBlock(BlockNode block, int shift) {
  switch (block) {
    case HeadingNode(:final level, :final inlines, :final inferred):
      final lifted = level - shift;
      return HeadingNode(
        level: lifted < 1 ? 1 : lifted,
        inlines: inlines,
        inferred: inferred,
      );
    case QuoteNode(:final children):
      return QuoteNode(_shiftBlocks(children, shift));
    case ListNode(:final ordered, :final items, :final start):
      return ListNode(
        ordered: ordered,
        start: start,
        items: [
          for (final item in items)
            ListItemNode(
              children: _shiftBlocks(item.children, shift),
              checked: item.checked,
            ),
        ],
      );
    default:
      return block;
  }
}
