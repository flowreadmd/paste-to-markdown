/// 白名单 DOM 清洗（SPEC §5.3）。
///
/// 白名单而非黑名单：粘贴来源无穷多，能枚举的只有「我们要什么」。不在白名单里的
/// 标签**不删内容，只拆壳**（children 上提），因为丢结构比丢内容轻得多 —— 唯一
/// 例外是 `script` / `svg` 这类壳里根本没有正文的标签，整棵删掉。
///
/// 顺序约束（SPEC §5.3）：`StructureInference` 与 `MathExtractor` 依赖
/// `class` / `style` / MathML 结构，必须在本文件之前跑完。data-* 属性同理 ——
/// adapter 要用它们，所以默认由 [keepDataAttributes] 保留，消费完再调
/// [stripDataAttributes]。
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' show parseFragment;

import 'radicals.dart';

/// 保留标签（SPEC §5.3）。
const _keepTags = {
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
  'p', 'br', 'hr',
  'strong', 'b', 'em', 'i', 'del', 's',
  'code', 'pre', 'blockquote',
  'ul', 'ol', 'li',
  'table', 'thead', 'tbody', 'tr', 'th', 'td',
  'a', 'img', 'figure', 'figcaption',
};

/// 连壳带内容一起删的标签：里面没有正文，拆壳只会漏出脚本源码或字形数据。
const _dropTags = {
  'script', 'style', 'link', 'meta',
  'nav', 'header', 'footer', 'aside',
  'iframe', 'form', 'button', 'svg',
  // SPEC 没列但同理：拆开只会漏出兜底文案或模板占位。
  'noscript', 'template', 'object', 'embed',
};

/// 保留属性（SPEC §5.3）：仅这几组，其余一律删。
///
/// `ol[start]` 是 SPEC 没列但必须留的一项：删掉它，从 3 开始的有序列表会静默变回
/// 从 1 开始 —— 那是内容错误，不是排版损失。属性值是纯数字，没有安全面。
///
/// `img[title]` 同理：它是纯文本、没有安全面，而下游（duNote）把并排图片行的标记
/// 存在 title 里 —— 删掉它，过一趟净化整行图片就拆回竖排。
const _allowedAttributes = {
  'a': {'href'},
  'img': {'src', 'alt', 'title'},
  'ol': {'start'},
  'th': {'colspan', 'rowspan'},
  'td': {'colspan', 'rowspan'},
};

const _zeroWidth = {0x200B, 0x200C, 0x200D, 0xFEFF};

/// 清洗 HTML 片段，返回可以交给 adapter / HTML→AST 的 DOM。
///
/// [keepDataAttributes] 为 true 时保留 `data-*`（adapter 要读飞书缩进、懒加载
/// `data-src`），消费完必须再调 [stripDataAttributes]。
DocumentFragment sanitizeHtml(String html, {bool keepDataAttributes = false}) =>
    sanitizeFragment(parseFragment(html),
        keepDataAttributes: keepDataAttributes);

/// 就地清洗已解析的片段。
///
/// `MathExtractor` / `StructureInference` 必须先在同一棵树上跑完（SPEC §5.3 顺序
/// 要求），它们拿到的是 DOM 而不是字符串，所以清洗入口必须能直接吃 DOM ——
/// 重新序列化再 parse 一遍会把它们刚插进去的占位节点又走一遍解析器的容错逻辑。
DocumentFragment sanitizeFragment(
  DocumentFragment fragment, {
  bool keepDataAttributes = false,
}) {
  _clean(fragment, keepData: keepDataAttributes, inCode: false);
  return fragment;
}

/// 删掉整棵树的 `data-*`。adapter 消费完 data-* 之后调用（SPEC §5.3）。
void stripDataAttributes(Node root) {
  if (root is Element) {
    root.attributes
        .removeWhere((key, _) => key.toString().toLowerCase().startsWith('data-'));
  }
  for (final child in root.nodes) {
    stripDataAttributes(child);
  }
}

void _clean(Node node, {required bool keepData, required bool inCode}) {
  for (final child in List<Node>.from(node.nodes)) {
    if (child is Comment) {
      child.remove();
      continue;
    }
    if (child is Text) {
      // 代码里的零宽字符交给 `normalizeCode` 处理：它要区分 U+200C/200D
      // （Join_Control，某些语言的合法标识符字符）和真正该删的零宽空格。
      if (!inCode) child.text = cleanupChars(child.text);
      continue;
    }
    if (child is! Element) {
      child.remove();
      continue;
    }
    final tag = child.localName?.toLowerCase() ?? '';
    if (_dropTags.contains(tag) || _isDecorative(child)) {
      child.remove();
      continue;
    }
    // 先清子树：拆壳会把 children 挪到上一层，挪完再走一遍等于白跑。
    _clean(child,
        keepData: keepData, inCode: inCode || tag == 'pre' || tag == 'code');
    if (!_keepTags.contains(tag)) {
      // 只装行内内容的块级壳换成 `<p>` 而不是拆掉：拆壳会把「一段」这件事一起
      // 拆没（SPEC §5.3）。整站用 `<div><span>` 排版的页面（飞书帮助中心：234 个
      // span / 124 个 div、只有 5 个 p）否则会塌成一整段。
      //
      // **代码块里换成换行**：`pre` / `code` 里的 `div` 是「一行」而不是「一段」，
      // 换成 `<p>` 会把代码切成一堆段落，直接拆壳又会把行首尾接在一起
      // （`<div>a</div><div>b</div>` → `ab`）。
      if (_blockishTags.contains(tag)) {
        if (inCode) {
          _unwrapAsLine(child);
          continue;
        }
        if (!_hasBlockChild(child)) {
          _renameToParagraph(child, keepData: keepData);
          continue;
        }
      }
      _unwrap(child);
      continue;
    }
    _cleanAttributes(child, keepData: keepData);
  }
}

/// 不在白名单里、但在页面里承担「一段」角色的标签。
///
/// 只收「块级壳」：`span` / `font` 这类行内壳仍然直接拆掉，否则每个变色的词都会
/// 变成一段。
const _blockishTags = {
  'div', 'section', 'article', 'main', 'details', 'summary',
  'address', 'dl', 'dt', 'dd',
};

/// 已经清洗过的子树里还有没有块级元素。
///
/// 只看**清洗后**的标签：`_clean` 是深度优先的，走到这里时里层的 `div` 要么已经
/// 换成 `<p>`、要么已经拆掉，所以判断只需认白名单里的块级标签。
bool _hasBlockChild(Element element) {
  for (final child in element.children) {
    if (_blockLevelTags.contains(child.localName)) return true;
    if (_hasBlockChild(child)) return true;
  }
  return false;
}

const _blockLevelTags = {
  'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
  'ul', 'ol', 'li', 'table', 'pre', 'blockquote', 'figure', 'hr',
};

/// 代码块里的块级壳：拆壳，但补一个换行。
///
/// 代码里的行边界是内容本身 —— 少一个 `\n`，两行代码就粘成一行，复制出去跑不了。
void _unwrapAsLine(Element element) {
  final parent = element.parentNode;
  if (parent == null) return;
  final index = parent.nodes.indexOf(element);
  final moved = List<Node>.from(element.nodes);
  for (final child in moved) {
    child.remove();
  }
  final last = moved.isEmpty ? null : moved.last;
  final endsWithNewline = last is Text && last.data.endsWith('\n');
  parent.nodes.insertAll(index + 1, [
    ...moved,
    if (!endsWithNewline) Text('\n'),
  ]);
  element.remove();
}

/// 把块级壳换成 `<p>`，保留 `data-*`（adapter 的结论挂在上面）。
void _renameToParagraph(Element element, {required bool keepData}) {
  final paragraph = Element.tag('p');
  if (keepData) {
    element.attributes.forEach((key, value) {
      if (key.toString().toLowerCase().startsWith('data-')) {
        paragraph.attributes[key] = value;
      }
    });
  }
  final moved = List<Node>.from(element.nodes);
  for (final child in moved) {
    child.remove();
  }
  paragraph.nodes.addAll(moved);
  element.replaceWith(paragraph);
}

/// 纯视觉的重复渲染，整棵删（SPEC §13 任务 3）。
///
/// `aria-hidden="true"` 的子树连屏幕阅读器都不读，正文里也不该有；KaTeX 的
/// `katex-html` 就是这么一层字形拷贝 —— 公式已经在 `MathExtractor` 里换成占位节点
/// 了，还能走到这里的只剩没认出来的残渣，拆壳只会漏出一串错位的字符。
bool _isDecorative(Element element) =>
    element.attributes['aria-hidden']?.trim().toLowerCase() == 'true' ||
    element.className.split(RegExp(r'\s+')).contains('katex-html');

/// 拆壳：把 element 的子节点原地提到它的位置上，再删掉 element 本身。
void _unwrap(Element element) {
  final parent = element.parentNode;
  if (parent == null) return;
  final index = parent.nodes.indexOf(element);
  final moved = List<Node>.from(element.nodes);
  for (final child in moved) {
    child.remove();
  }
  parent.nodes.insertAll(index + 1, moved);
  element.remove();
}

void _cleanAttributes(Element element, {required bool keepData}) {
  final allowed = _allowedAttributes[element.localName] ?? const <String>{};
  element.attributes.removeWhere((key, _) {
    final name = key.toString().toLowerCase();
    if (keepData && name.startsWith('data-')) return false;
    return !allowed.contains(name);
  });
  // 白名单只管属性名，不管值。`href="javascript:..."` 完全符合「a[href]」，
  // 但笔记会被渲染成可点击链接，等于把粘贴来的脚本挂到了用户手上。
  for (final name in const ['href', 'src']) {
    final value = element.attributes[name];
    if (value != null && !_isSafeUrl(value, forImage: name == 'src')) {
      element.attributes.remove(name);
    }
  }
}

/// 链接 [href]：允许 http(s) / mailto / file / 相对路径 / `data:image`，其余一律丢。
///
/// 图片 [src]（[forImage]）放得更宽：图片渲染不出来最多是一张坏图，不会执行脚本，
/// 所以只挡 `javascript:` / `vbscript:` 这类伪协议与非图片的 `data:`。放宽是为了留住
/// `cid:` / `evernotecid:` / `x-…` 这些**内嵌资源方案**的私有 scheme —— WebArchive
/// 等来源的图就挂在这些地址上，字节由本地化那一步（`image_localizer`）用资源表补齐。
bool _isSafeUrl(String url, {bool forImage = false}) {
  // 先去掉所有控制字符与空白：`java\tscript:` 这类写法浏览器照样会执行。
  final compact =
      String.fromCharCodes(url.codeUnits.where((c) => c > 0x20)).toLowerCase();
  final match = RegExp(r'^([a-z][a-z0-9+.\-]*):').firstMatch(compact);
  if (match == null) return true; // 相对路径 / 锚点 / 协议相对地址
  final scheme = match.group(1)!;
  if (scheme == 'data') return compact.startsWith('data:image/');
  if (forImage) {
    return !const {'javascript', 'vbscript'}.contains(scheme);
  }
  return const {'http', 'https', 'mailto', 'file'}.contains(scheme);
}

/// 字符级文本清理（SPEC §5.3）：零宽字符删除、`&nbsp;` → 普通空格、
/// 部首码位归一到统一汉字（见 [equivalentIdeographOf]）。
///
/// 单独暴露是因为纯文本粘贴路径不过 DOM，也需要同一套清理。
///
/// 部首那一步是**码位纠正**而不是造字：PDF 复制出来的「统⼀」「可⻅」字形对、码位
/// 错，留着会让全文检索与大纲断在这里。只查一次 rune 就返回，热路径上多不了几个
/// 纳秒 —— 绝大多数文本一个部首都没有。
String cleanupChars(String text) {
  var out = text.replaceAll('\u00A0', ' ');
  if (out.runes.any(_zeroWidth.contains)) {
    out = String.fromCharCodes(out.runes.where((r) => !_zeroWidth.contains(r)));
  }
  if (out.runes.any((r) => equivalentIdeographOf(r) != null)) {
    out = String.fromCharCodes(
      out.runes.map((r) => equivalentIdeographOf(r) ?? r),
    );
  }
  return out;
}

/// 行级文本清理（SPEC §5.3）：行尾空白、连续 3+ 空行压成 1 个空行。
///
/// **只能作用在输入侧**（纯文本粘贴、DOM 里的整段文本），不能作用在
/// `emitMarkdown` 的产物上 —— Markdown 的硬换行就是行尾两个空格，剥掉就没了。
String cleanupLines(String text) {
  final normalized = cleanupChars(text).replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  return normalized
      .replaceAll(RegExp(r'[ \t]+$', multiLine: true), '')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n');
}
