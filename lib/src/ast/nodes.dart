/// 统一 AST（SPEC §5.1）。
///
/// 为什么不从 HTML 直接拼 Markdown：表格与嵌套列表需要「先看全局再决定输出」，
/// 而且未来还要输出 HTML/PDF。AST 是唯一的中间事实。
///
/// [MathNode] / [ImageNode] 同时是块级与行内节点 —— 独立成段的公式和图片走块级，
/// 夹在文字里的走行内，两者数据完全一样，没必要拆成两个类。
library;

// 表格节点单独放一个文件，但必须同库（sealed 继承限制）。
part 'table.dart';


sealed class AstNode {
  const AstNode();
}

sealed class BlockNode extends AstNode {
  const BlockNode();
}

sealed class InlineNode extends AstNode {
  const InlineNode();
}

/// 一篇笔记的根节点。
final class DocumentNode extends AstNode {
  const DocumentNode(this.blocks);

  final List<BlockNode> blocks;
}

final class HeadingNode extends BlockNode {
  const HeadingNode({
    required this.level,
    required this.inlines,
    this.inferred = false,
  });

  /// 1~6。
  final int level;
  final List<InlineNode> inlines;

  /// true 表示这个标题是 [StructureInference] 从字号/字重推断出来的，不是真 `<hN>`。
  final bool inferred;
}

final class ParagraphNode extends BlockNode {
  const ParagraphNode(this.inlines);

  final List<InlineNode> inlines;
}

final class QuoteNode extends BlockNode {
  const QuoteNode(this.children, {this.alertType});

  final List<BlockNode> children;

  /// GitHub 风格提示块（callout）的类型关键字（note/tip/important/warning/caution）。
  /// null = 普通引用。有值时 [markdown] 首行吐 `> [!TYPE]`，app 渲染层据此画彩盒
  /// （F2.18）。来源 callout 的识别与类型映射在 `adapt/adapter.dart`。
  final String? alertType;
}

final class ListNode extends BlockNode {
  const ListNode({required this.ordered, required this.items, this.start = 1});

  final bool ordered;
  final List<ListItemNode> items;
  final int start;
}

final class ListItemNode extends AstNode {
  const ListItemNode({required this.children, this.checked});

  final List<BlockNode> children;

  /// null 表示普通列表项；非 null 表示任务列表项。
  final bool? checked;
}

final class CodeBlockNode extends BlockNode {
  const CodeBlockNode({required this.code, this.language});

  final String code;

  /// 归一后的语言标识，未知则 null（不猜测，见 SPEC §5.4(9) 规则 9）。
  final String? language;
}

final class ThematicBreakNode extends BlockNode {
  const ThematicBreakNode();
}

final class MermaidNode extends BlockNode {
  const MermaidNode(this.source);

  /// mermaid 源码。只在能拿到源码时才产生这个节点，绝不从 SVG 硬造。
  final String source;
}

/// 公式（SPEC §5.4(5)）。`isBlock` 决定输出 `$$...$$` 还是 `$...$`。
final class MathNode extends AstNode implements BlockNode, InlineNode {
  const MathNode({required this.tex, required this.isBlock, this.isLossy = false});

  final String tex;
  final bool isBlock;

  /// true 表示没能拿到 LaTeX 源码，[tex] 只是渲染产物的纯文本兜底。
  final bool isLossy;
}

final class ImageNode extends AstNode implements BlockNode, InlineNode {
  const ImageNode({required this.src, this.alt = '', this.title = ''});

  /// 原始地址。图片本地化在 app 层做，parser 只如实记录（SPEC §5.4(7)）。
  final String src;
  final String alt;

  /// 图片 title（`![alt](src "title")` 的第三段）。如实带过来、如实写回去 ——
  /// app 层把并排图片行的标记存在这里（`image_row.dart` 的 `dunote:row=`），
  /// 过一趟净化管线丢了它，并排行就拆回竖排。
  final String title;
}

// ---------------------------------------------------------------- 行内节点

final class TextNode extends InlineNode {
  const TextNode(this.text);

  final String text;
}

final class StrongNode extends InlineNode {
  const StrongNode(this.children);

  final List<InlineNode> children;
}

final class EmphasisNode extends InlineNode {
  const EmphasisNode(this.children);

  final List<InlineNode> children;
}

final class StrikeNode extends InlineNode {
  const StrikeNode(this.children);

  final List<InlineNode> children;
}

final class CodeSpanNode extends InlineNode {
  const CodeSpanNode(this.code);

  final String code;
}

final class LinkNode extends InlineNode {
  const LinkNode({required this.href, required this.children});

  final String href;
  final List<InlineNode> children;
}

/// 硬换行（`<br>`）。输出为行尾两个空格。
final class LineBreakNode extends InlineNode {
  const LineBreakNode();
}
