/// 伪标题推断（SPEC §5.4(2)）。
///
/// 飞书 / 公众号里的标题往往不是 `<h2>`，而是 `<p><span style="font-size:20px;
/// font-weight:bold">` —— 样式一被 Sanitizer 剥掉，整篇文章就摊成一堆平级段落。
/// 所以在清洗**之前**读一次 `font-size` / `font-weight`，把结论落成
/// `data-dunote-heading`，样式随后照删。
///
/// 判定按 SPEC：正文字号中位数当基线 → 明显大于基线且加粗、且不长（< 60 字）、
/// 独立成段 → 提升为标题 → 按字号聚类分配 H1/H2/H3，最多三级。
///
/// 宁可漏判也不误判：加粗那一条上放宽的**代价**是把强调句误升成标题，把一篇笔记
/// 切得七零八落。所以「不加粗」这条路要求字号差大得多（[_sizeRatioNoBold]）——
/// 邮件正文里 40px 的「热门资讯」对 14px 的正文是 2.9 倍，一眼就是标题；而 1.15 倍
/// 的不加粗段落更可能只是导语或者引文。
///
/// 例外是 [_inferBoldOnly] 那条兜底：公众号那种「整段加粗、字号和正文一样」的标题
/// 上面两条一条都命中不了，所以在**全篇几乎没有结构**时才额外放松一次。
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' show parseFragment;

import '../sanitize/markers.dart';
import 'inline_style.dart';

/// 明显大于基线的判定阈值：同一份文档里正文与标题的字号差通常在 1.2 倍以上，
/// 1.15 留一点余量，又能挡住 16px / 17px 这种正文内部的抖动。
const _sizeRatio = 1.15;

/// 没加粗时要求的字号倍数。整段加粗是「这是标题」的第二个独立证据，缺了它就只能
/// 靠字号说话，门槛得抬到「大一圈」而不是「大一点」。
const _sizeRatioNoBold = 1.4;

/// 「较短」的上界（SPEC §5.4(2)）。
const _maxHeadingChars = 60;

/// 加粗必须覆盖整段：只有半句加粗的那是强调，不是标题。
const _boldCoverage = 0.9;

/// 就地给 [fragment] 里的伪标题打上 [inferredHeadingAttribute]。
void inferStructure(DocumentFragment fragment) {
  final candidates = <_Candidate>[];
  _collect(fragment, candidates);
  final baseline = _baseline(candidates);
  final promoted = baseline == null
      ? const <_Candidate>[]
      : [
          for (final c in candidates)
            if (_isHeading(c, baseline)) c,
        ];

  if (promoted.isNotEmpty) {
    // 文档里已经有真 `<h1-6>` 时，字号与某个真标题相同的伪标题**直接取那个真标题的层级**。
    // 否则同一级的标题会被分成两级：WPS 把「标题 3」导出成 `<h3>`，却把样式略有不同（没加粗）
    // 的同级标题导成普通段落，只按伪标题自己排名的话，它们会拿到 H1，和旁边的 `###` 平级的
    // 城市标题一个 `#` 一个 `###`。
    final realLevels = _realHeadingLevels(fragment);
    final free = <_Candidate>[];
    for (final candidate in promoted) {
      final real = _levelOfSameSize(realLevels, candidate.size!);
      if (real != null) {
        _mark(candidate.element, real);
      } else {
        free.add(candidate);
      }
    }
    // 其余的按字号从大到小聚类成层级；SPEC 限定最多三级，更小的字号一律并入 H3。
    final sizes = {for (final c in free) c.size!}.toList()
      ..sort((a, b) => b.compareTo(a));
    for (final candidate in free) {
      final rank = sizes.indexOf(candidate.size!);
      _mark(candidate.element, rank + 1 > 3 ? 3 : rank + 1);
    }
  }

  _inferBoldOnly(fragment, candidates, promoted);
  _alignNumberedHeadings(fragment, candidates);
}

/// 标题开头的「编号形状」：`1.4 `→ `N.N`，`PART 2:` → `PART N`，`第三章` → `第N章`。
/// 没有编号返回 null。只看开头那一小段，不去理解内容。
String? _numberShape(String text) {
  final t = text.trim();
  // 前缀：`第` / `제`（第3章、제2장）或一个词加空格（Chapter 1、Kapitel 2、Section 3.1、PART 2）。
  // 词是任何语言的字母（`\p{L}`），不枚举「章节」怎么说——枚举必然漏掉某门语言。
  final m = RegExp(
    r'^(第|제|\p{L}{2,14}\.?\s+)?([0-9０-９一二三四五六七八九十百零]+(?:\.[0-9]+)*)\s*([章节篇部分条款장절편부조항:：.、)）]?)',
    unicode: true,
  ).firstMatch(t);
  if (m == null) return null;
  final prefix = m.group(1)?.trim().replaceAll(RegExp(r'\.$'), '') ?? '';
  final number = m.group(2)!.replaceAll(RegExp(r'[0-9０-９一二三四五六七八九十百零]+'), 'N');
  return '$prefix$number${m.group(3) ?? ''}';
}

/// 文档里已经有 `<h1-6>` / 推断出的标题时，**同一种编号形状**的短加粗段落取同一层级。
///
/// 实测一份 WPS 文档：`1.4 …`、`1.5 …`、`PART 2: …` 是真 `<h3>`，而同一组里的 `1.1`~`1.3`、
/// `1.6`、`PART 1` 只是整段加粗、字号与正文相同的段落 —— 没有字号差，推断不会碰它们；
/// 而这类文档因为已经有标题，兜底的「纯加粗」那条也不会启用。结果是一级目录里一半条目是
/// 标题、一半是加粗正文，目录链接也只对得上一半。
///
/// 这里**不凭编号去认标题**（那需要理解内容，换一种文体就失效），只拿已有标题当证据：
/// 某种编号形状至少在两个已有标题上出现过，才让同形状的短加粗段落跟它们一个层级。
void _alignNumberedHeadings(DocumentFragment fragment, List<_Candidate> candidates) {
  final levelsByShape = <String, List<int>>{};
  for (final heading in fragment.querySelectorAll('h1,h2,h3,h4,h5,h6,p[$inferredHeadingAttribute]')) {
    final shape = _numberShape(heading.text);
    if (shape == null) continue;
    final level = heading.localName!.startsWith('h') && heading.localName!.length == 2
        ? int.tryParse(heading.localName!.substring(1))
        : int.tryParse(heading.attributes[inferredHeadingAttribute] ?? '');
    if (level != null) levelsByShape.putIfAbsent(shape, () => []).add(level);
  }
  levelsByShape.removeWhere((_, levels) => levels.length < 2);
  if (levelsByShape.isEmpty) return;

  for (final c in candidates) {
    if (c.element.attributes.containsKey(inferredHeadingAttribute)) continue;
    if (c.isLinkOnly || c.chars >= _maxHeadingChars || c.boldRatio < _boldCoverage) continue;
    final shape = _numberShape(c.element.text);
    final levels = shape == null ? null : levelsByShape[shape];
    if (levels == null) continue;
    // 众数；打平取层级数字小的（更靠上）。
    final counts = <int, int>{};
    for (final l in levels) {
      counts[l] = (counts[l] ?? 0) + 1;
    }
    final best = (counts.entries.toList()
          ..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key)))
        .first
        .key;
    _mark(c.element, best);
  }
}

/// 真标题的（字号 → 最高层级）。字号取标题里覆盖字数最多的那个；没声明字号的标题不参与。
Map<double, int> _realHeadingLevels(DocumentFragment fragment) {
  final levels = <double, int>{};
  for (final heading in fragment.querySelectorAll('h1,h2,h3,h4,h5,h6')) {
    final size = _measure(heading).dominantSize;
    final level = int.tryParse(heading.localName!.substring(1));
    if (size == null || level == null) continue;
    final known = levels[size];
    if (known == null || level < known) levels[size] = level;
  }
  return levels;
}

/// 字号差不超过 0.75px（约半个磅）算同一档：pt→px 换算和四舍五入会有零点几的出入。
int? _levelOfSameSize(Map<double, int> levels, double size) {
  int? best;
  var bestGap = 0.75;
  for (final entry in levels.entries) {
    final gap = (entry.key - size).abs();
    if (gap <= bestGap) {
      best = entry.value;
      bestGap = gap;
    }
  }
  return best;
}

bool _isHeading(_Candidate candidate, double baseline) {
  final size = candidate.size;
  if (size == null) return false;
  if (candidate.chars >= _maxHeadingChars) return false;
  if (candidate.isLinkOnly) return false;
  final bold = candidate.boldRatio >= _boldCoverage;
  return size >= baseline * (bold ? _sizeRatio : _sizeRatioNoBold);
}

/// 兜底：**没有字号差**的纯加粗伪标题。
///
/// 公众号（含小程序里的文章页）的章节标题往往就是「整段加粗、字号和正文一样」，
/// 上面那条按字号的判定一条都命中不了 —— 实测一篇 13 章 99 条的规范性文件，最后
/// 只剩 1 个真标题，大纲、吸顶栏、`§` 跳转同时失效。
///
/// 放松判定的代价是可能把「加粗的强调句」误升成标题，所以四个条件全部要满足：
/// ① 整段加粗；② 短（同 [_maxHeadingChars]）；③ 全篇这种段落**至少两个**（孤零零
/// 一段加粗是强调，反复出现才是结构）；④ 全篇原本**几乎没有结构**（真标题加上按
/// 字号提升的合计 ≤ 1，也就是顶多只有一个标题）。有正常标题的文档一条都不会变。
///
/// 层级一律给 H2（不按「第X章 / 第X节」之类的文字模式分级）：那需要代码去认内容，
/// 换一种文体就失效；拉平之后大纲仍然按原顺序列出全部条目，只是少一层缩进。
void _inferBoldOnly(
  DocumentFragment fragment,
  List<_Candidate> candidates,
  List<_Candidate> promoted,
) {
  final existing = fragment.querySelectorAll('h1,h2,h3,h4,h5,h6').length;
  if (existing + promoted.length > 1) return;

  final boldOnly = [
    for (final c in candidates)
      if (!promoted.contains(c) &&
          !c.isLinkOnly &&
          c.boldRatio >= _boldCoverage &&
          c.chars < _maxHeadingChars)
        c,
  ];
  if (boldOnly.length < 2) return;
  for (final candidate in boldOnly) {
    _mark(candidate.element, 2);
  }
}

/// 便捷入口：解析 + 推断，返回的片段可以继续交给 `extractMath` / `sanitizeFragment`。
DocumentFragment inferStructureFromHtml(String html) {
  final fragment = parseFragment(html);
  inferStructure(fragment);
  return fragment;
}

/// `div` 上的标记活不到 AST：Sanitizer 会把它拆壳，属性跟着壳一起没了。
/// 所以顺手换成 `<p>` —— 反正它本来就是「一段话」。
void _mark(Element element, int level) {
  if (element.localName == 'p') {
    element.attributes[inferredHeadingAttribute] = '$level';
    return;
  }
  final replacement = Element.tag('p')
    ..attributes[inferredHeadingAttribute] = '$level'
    ..nodes.addAll(element.nodes.toList());
  element.replaceWith(replacement);
}

class _Candidate {
  _Candidate(this.element,
      {required this.size,
      required this.boldRatio,
      required this.linkRatio,
      required this.chars});

  final Element element;

  /// 覆盖字数最多的那个字号（px）；整段都没声明字号时为 null。
  final double? size;
  final double boldRatio;

  /// 落在 `<a>` 里的字的占比。
  final double linkRatio;
  final int chars;

  /// 整段就是一个链接：导航项、「点击查看详情 >>」这类按钮。文章的**章节标题**是
  /// 文字，不是链接 —— 邮件模板里这种大字号纯链接一抓一把（那封邮件的 4 个导航项
  /// 是 28px、CTA 是 24px），全升成标题的话大纲里净是「富国官网」「在线客服」。
  bool get isLinkOnly => linkRatio >= _boldCoverage;
}

/// 整段文字都不会被拆开看的容器：里面的字号说明的是代码/表格排版，不是正文层级。
const _skipTags = {
  'pre', 'code', 'table', 'script', 'style', 'li',
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
};

/// 出现它就说明这个容器不是「一段话」，得继续往里找。
const _blockTags = {
  'p', 'div', 'section', 'article', 'figure', 'figcaption', 'blockquote',
  'ul', 'ol', 'li', 'table', 'pre', 'hr', 'br',
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
};

void _collect(Node node, List<_Candidate> out) {
  for (final child in node.nodes) {
    if (child is! Element) continue;
    final tag = child.localName ?? '';
    if (_skipTags.contains(tag)) continue;
    if ((tag == 'p' || tag == 'div') && !_hasBlockChild(child)) {
      final measure = _measure(child);
      if (measure.chars > 0) {
        out.add(_Candidate(
          child,
          size: measure.dominantSize,
          boldRatio: measure.boldRatio,
          linkRatio: measure.linkRatio,
          chars: measure.chars,
        ));
      }
      continue;
    }
    _collect(child, out);
  }
}

bool _hasBlockChild(Element element) {
  for (final child in element.children) {
    if (_blockTags.contains(child.localName)) return true;
    if (_hasBlockChild(child)) return true;
  }
  return false;
}

/// 正文基线：按字数加权取中位数。
///
/// 不用「段落数中位数」：一篇笔记可能有十个短标题、三段长正文，按段落数会把标题
/// 字号选成基线，于是谁也升不上去。字数加权天然偏向正文。
double? _baseline(List<_Candidate> candidates) {
  final weights = <double, int>{};
  var total = 0;
  for (final candidate in candidates) {
    final size = candidate.size;
    if (size == null) continue;
    weights[size] = (weights[size] ?? 0) + candidate.chars;
    total += candidate.chars;
  }
  if (total == 0) return null;
  final sizes = weights.keys.toList()..sort();
  var seen = 0;
  for (final size in sizes) {
    seen += weights[size]!;
    if (seen * 2 >= total) return size;
  }
  return sizes.last;
}

class _Measure {
  final sizes = <double, int>{};
  int bold = 0;
  int link = 0;
  int chars = 0;

  double get boldRatio => chars == 0 ? 0 : bold / chars;
  double get linkRatio => chars == 0 ? 0 : link / chars;

  /// 覆盖字数最多的字号；打平时取大的（标题里混进小字注释时不该被拉低）。
  double? get dominantSize {
    double? best;
    var bestChars = 0;
    for (final entry in sizes.entries) {
      if (entry.value > bestChars ||
          (entry.value == bestChars && best != null && entry.key > best)) {
        best = entry.key;
        bestChars = entry.value;
      }
    }
    return best;
  }
}

_Measure _measure(Element element) {
  final measure = _Measure();
  _walk(element, measure, _declaredSize(element), _isBold(element, false),
      element.localName == 'a');
  return measure;
}

void _walk(Node node, _Measure measure, double? size, bool bold, bool inLink) {
  for (final child in node.nodes) {
    if (child is Text) {
      final chars = child.text.replaceAll(_whitespaceRun, '').length;
      if (chars == 0) continue;
      measure.chars += chars;
      if (bold) measure.bold += chars;
      if (inLink) measure.link += chars;
      if (size != null) {
        measure.sizes[size] = (measure.sizes[size] ?? 0) + chars;
      }
      continue;
    }
    if (child is! Element) continue;
    _walk(child, measure, _declaredSize(child) ?? size, _isBold(child, bold),
        inLink || child.localName == 'a');
  }
}

bool _isBold(Element element, bool inherited) {
  final tag = element.localName;
  if (tag == 'b' || tag == 'strong') return true;
  final weight = styleDeclaration(element, 'font-weight');
  if (weight == null) return inherited;
  final numeric = int.tryParse(weight);
  if (numeric != null) return numeric >= 600;
  switch (weight) {
    case 'bold':
    case 'bolder':
      return true;
    case 'normal':
    case 'lighter':
      return false;
    default:
      return inherited;
  }
}

double? _declaredSize(Element element) =>
    cssLengthPx(styleDeclaration(element, 'font-size'));

final _whitespaceRun = RegExp(r'\s+');
