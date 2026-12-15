/// 公式还原（SPEC §5.4(5)）。
///
/// KaTeX / MathJax 复制出来的是**渲染产物** —— 几十个 `<span>` 拼出的字形，直接
/// 净化会得到一串乱码。幸运的是渲染器普遍会把源码留在 DOM 里：KaTeX 的
/// `<annotation encoding="application/x-tex">` 就是原始 LaTeX。三级退路：
///
/// 1. `annotation[encoding="application/x-tex"]` → 原样取用，无损
/// 2. `<math>` MathML → 最小映射表转 LaTeX（分式/上下标/根号/求和/矩阵）
/// 3. 都没有 → 取容器纯文本并标 `isLossy`，UI 据此提示「公式可能不准」
///
/// **必须在 Sanitizer 之前跑**：`class` / `math` / `svg` 是判定依据，清洗之后就没了。
/// 提取完把整个容器替换成 `<code data-dunote-math="i">` 占位节点，下标指向返回列表。
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' show parseFragment;

import '../ast/nodes.dart';
import '../sanitize/markers.dart';

/// 就地把 [fragment] 里的公式容器换成占位节点，返回按下标对应的公式列表。
List<MathNode> extractMath(DocumentFragment fragment) {
  final maths = <MathNode>[];
  for (final container in _findContainers(fragment)) {
    final tex = _extractTex(container.element);
    if (tex.tex.isEmpty) continue;
    final placeholder = Element.tag('code')
      ..attributes[mathMarkerAttribute] = '${maths.length}';
    maths.add(MathNode(
      tex: tex.tex,
      isBlock: container.isBlock,
      isLossy: tex.isLossy,
    ));
    container.element.replaceWith(placeholder);
  }
  return maths;
}

/// 便捷入口：解析 + 提取，返回的片段可以直接交给 `sanitizeFragment`。
({DocumentFragment fragment, List<MathNode> maths}) extractMathFromHtml(
  String html,
) {
  final fragment = parseFragment(html);
  return (fragment: fragment, maths: extractMath(fragment));
}

class _Container {
  const _Container(this.element, {required this.isBlock});

  final Element element;
  final bool isBlock;
}

/// 按文档顺序找出最外层的公式容器。
///
/// 只取最外层：`katex-display` 里面还套着 `katex`，两个都算会把同一个公式提取两遍。
List<_Container> _findContainers(Node root) {
  final found = <_Container>[];

  void walk(Node node) {
    for (final child in node.nodes) {
      if (child is! Element) continue;
      final kind = _classify(child);
      if (kind != null) {
        found.add(_Container(child, isBlock: kind));
        continue; // 不再往里走
      }
      walk(child);
    }
  }

  walk(root);
  return found;
}

/// 返回 null 表示不是公式容器；返回 true / false 表示块级 / 行内。
bool? _classify(Element element) {
  final tag = element.localName ?? '';
  final classes = element.className.split(RegExp(r'\s+')).toSet();

  if (classes.contains('katex-display')) return true;
  if (classes.contains('katex')) return _isBlockByPosition(element);

  // MathJax v3：`<mjx-container display="true">`。
  if (tag == 'mjx-container') {
    return element.attributes['display'] == 'true' ||
        _isBlockByPosition(element);
  }

  // MathJax v2 把源码放在 `<script type="math/tex">` 里。
  if (tag == 'script') {
    final type = element.attributes['type']?.toLowerCase() ?? '';
    if (!type.startsWith('math/tex')) return null;
    return type.contains('mode=display');
  }

  // 裸 MathML（Word、部分编辑器）。
  if (tag == 'math') {
    return element.attributes['display'] == 'block' ||
        _isBlockByPosition(element);
  }
  return null;
}

/// 独立成段 → 块级（SPEC §5.4(5)）。
///
/// 判定是「同级里没有别的正文」：公式前后只剩空白文本节点时，它本来就是自己一段。
bool _isBlockByPosition(Element element) {
  final parent = element.parent;
  if (parent == null) return false;
  for (final sibling in parent.nodes) {
    if (sibling == element) continue;
    if (sibling is Text) {
      if (sibling.text.trim().isNotEmpty) return false;
      continue;
    }
    if (sibling is Element) return false;
  }
  return true;
}

({String tex, bool isLossy}) _extractTex(Element container) {
  // MathJax v2 的 script 容器：内容本身就是 LaTeX。
  if (container.localName == 'script') {
    return (tex: _cleanTex(container.text), isLossy: false);
  }

  final annotation = _firstWhere(
    container,
    (e) =>
        e.localName == 'annotation' &&
        (e.attributes['encoding'] ?? '').toLowerCase() == 'application/x-tex',
  );
  if (annotation != null) {
    final tex = _cleanTex(annotation.text);
    if (tex.isNotEmpty) return (tex: tex, isLossy: false);
  }

  final math = container.localName == 'math'
      ? container
      : _firstWhere(container, (e) => e.localName == 'math');
  if (math != null) {
    final converted = _MathmlToLatex().convert(math);
    final tex = _cleanTex(converted.tex);
    if (tex.isNotEmpty) return (tex: tex, isLossy: converted.isLossy);
  }

  // 退路 2：纯文本兜底。渲染产物的文字往往缺空格、上下标错位，所以一律标有损。
  final mathml = _firstWhere(
    container,
    (e) => e.className.split(RegExp(r'\s+')).contains('katex-mathml'),
  );
  final text = _cleanTex((mathml ?? container).text);
  return (tex: text, isLossy: true);
}

Element? _firstWhere(Element root, bool Function(Element) test) {
  for (final child in root.children) {
    if (test(child)) return child;
    final nested = _firstWhere(child, test);
    if (nested != null) return nested;
  }
  return null;
}

/// 去掉源码里附带的定界符与多余空白。
///
/// 有些站点的 annotation 里连 `\[ ... \]` 一起存了；emitter 会自己补 `$` / `$$`，
/// 留着就成了 `$$\[x\]$$`。
String _cleanTex(String raw) {
  var tex = raw.trim();
  for (final pair in const [
    (r'\[', r'\]'),
    (r'\(', r'\)'),
    (r'$$', r'$$'),
  ]) {
    if (tex.length > pair.$1.length + pair.$2.length &&
        tex.startsWith(pair.$1) &&
        tex.endsWith(pair.$2)) {
      tex = tex.substring(pair.$1.length, tex.length - pair.$2.length).trim();
      break;
    }
  }
  if (tex.length > 2 && tex.startsWith(r'$') && tex.endsWith(r'$')) {
    tex = tex.substring(1, tex.length - 1).trim();
  }
  return tex;
}

/// MathML → LaTeX 的最小映射（SPEC §5.4(5) 退路 1）。
///
/// 只覆盖笔记里真会出现的结构：分式、上下标、根号、求和/积分的上下限、矩阵。
/// 碰到映射表以外的元素就吐出它的纯文本并把 `isLossy` 置真 —— 宁可标一句
/// 「可能不准」，也不要静默丢掉公式。
class _MathmlToLatex {
  bool _isLossy = false;

  ({String tex, bool isLossy}) convert(Element math) =>
      (tex: _nodes(math.nodes), isLossy: _isLossy);

  String _nodes(List<Node> nodes) {
    final parts = <String>[];
    for (final node in nodes) {
      if (node is Element) {
        parts.add(_element(node));
      } else if (node is Text) {
        parts.add(_symbol(node.text.trim()));
      }
    }
    return _join(parts);
  }

  /// 拼接时给命令补空格：`\sum` 紧跟字母会连成 `\sumx`，那已经不是同一个公式了。
  String _join(List<String> parts) {
    final buffer = StringBuffer();
    var tail = '';
    for (final part in parts) {
      if (part.isEmpty) continue;
      if (_trailingCommand.hasMatch(tail) && _leadingLetter.hasMatch(part)) {
        buffer.write(' ');
      }
      buffer.write(part);
      tail = part;
    }
    return buffer.toString();
  }

  String _element(Element element) {
    switch (element.localName) {
      case 'math':
      case 'semantics':
      case 'mrow':
      case 'mstyle':
      case 'mpadded':
      case 'merror':
      case 'mphantom':
        return _nodes(element.nodes);

      // annotation 分支是源码而不是可见内容：真有 x-tex 的话上游早就用了。
      case 'annotation':
      case 'annotation-xml':
        return '';

      case 'mi':
      case 'mn':
      case 'mo':
      case 'mtext':
      case 'ms':
        return _symbol(element.text.trim());
      case 'mspace':
        return r'\ ';

      case 'mfrac':
        final kids = _childTex(element, 2);
        return '\\frac{${kids[0]}}{${kids[1]}}';
      case 'msup':
        final kids = _childTex(element, 2);
        return '${_brace(kids[0])}^{${kids[1]}}';
      case 'msub':
        final kids = _childTex(element, 2);
        return '${_brace(kids[0])}_{${kids[1]}}';
      case 'msubsup':
        final kids = _childTex(element, 3);
        return '${_brace(kids[0])}_{${kids[1]}}^{${kids[2]}}';
      case 'msqrt':
        return '\\sqrt{${_nodes(element.nodes)}}';
      case 'mroot':
        final kids = _childTex(element, 2);
        return '\\sqrt[${kids[1]}]{${kids[0]}}';

      // 上下限：底是算符（∑ ∫ lim）时用 _ / ^，否则只能靠 \underset / \overset。
      case 'munder':
        final kids = _childTex(element, 2);
        return _isOperatorBase(element)
            ? '${kids[0]}_{${kids[1]}}'
            : '\\underset{${kids[1]}}{${kids[0]}}';
      case 'mover':
        final kids = _childTex(element, 2);
        return _isOperatorBase(element)
            ? '${kids[0]}^{${kids[1]}}'
            : '\\overset{${kids[1]}}{${kids[0]}}';
      case 'munderover':
        final kids = _childTex(element, 3);
        return '${kids[0]}_{${kids[1]}}^{${kids[2]}}';

      case 'mtable':
        return _table(element);
      case 'mfenced':
        final open = element.attributes['open'] ?? '(';
        final close = element.attributes['close'] ?? ')';
        final sep = element.attributes['separators'] ?? ',';
        final parts = [for (final child in element.children) _element(child)];
        return '$open${parts.join(sep)}$close';

      default:
        _isLossy = true;
        return _symbol(element.text.trim());
    }
  }

  String _table(Element element) {
    final rows = <String>[];
    for (final row in element.children) {
      if (row.localName != 'mtr' && row.localName != 'mlabeledtr') continue;
      final cells = <String>[];
      for (final cell in row.children) {
        if (cell.localName != 'mtd') continue;
        cells.add(_nodes(cell.nodes));
      }
      if (cells.isNotEmpty) rows.add(cells.join(' & '));
    }
    if (rows.isEmpty) return '';
    return '\\begin{matrix} ${rows.join(' \\\\ ')} \\end{matrix}';
  }

  /// 只取元素子节点，不足 [count] 个补空串 —— 残缺的 MathML 不该让转换崩掉。
  List<String> _childTex(Element element, int count) {
    final out = [for (final child in element.children) _element(child)];
    while (out.length < count) {
      out.add('');
    }
    return out;
  }

  bool _isOperatorBase(Element element) =>
      element.children.isNotEmpty && element.children.first.localName == 'mo';

  String _symbol(String raw) {
    if (raw.isEmpty) return '';
    final whole = _mathmlSymbols[raw];
    if (whole != null) return whole;
    // 逐字符再试一遍：`α+β` 这种混排的文本节点也能还原。
    final buffer = StringBuffer();
    for (final rune in raw.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(_mathmlSymbols[char] ?? char);
    }
    return buffer.toString();
  }

  String _brace(String tex) => tex.length == 1 ? tex : '{$tex}';
}

final _trailingCommand = RegExp(r'\\[A-Za-z]+$');
final _leadingLetter = RegExp('^[A-Za-z]');

/// MathML 里是 Unicode 字符，LaTeX 里是命令。只收笔记里真会出现的那一小撮。
const _mathmlSymbols = {
  // 算符与关系
  '−': '-', '×': r'\times', '÷': r'\div', '⋅': r'\cdot', '·': r'\cdot',
  '≤': r'\leq', '≥': r'\geq', '≠': r'\neq', '≈': r'\approx', '≡': r'\equiv',
  '≅': r'\cong', '∼': r'\sim', '∝': r'\propto', '±': r'\pm', '∓': r'\mp',
  '∑': r'\sum', '∏': r'\prod', '∫': r'\int', '∮': r'\oint',
  '∞': r'\infty', '∂': r'\partial', '∇': r'\nabla', '√': r'\sqrt',
  '→': r'\to', '←': r'\leftarrow', '⇒': r'\Rightarrow', '⇔': r'\Leftrightarrow',
  '∈': r'\in', '∉': r'\notin', '⊂': r'\subset', '⊆': r'\subseteq',
  '∪': r'\cup', '∩': r'\cap', '∅': r'\emptyset',
  '∀': r'\forall', '∃': r'\exists', '¬': r'\neg', '∧': r'\land', '∨': r'\lor',
  '∘': r'\circ', '⊕': r'\oplus', '⊗': r'\otimes',
  '…': r'\dots', '⋯': r'\cdots', '⋮': r'\vdots', '⋱': r'\ddots',
  '′': "'", '″': "''", '∠': r'\angle', '°': r'^{\circ}',
  // 函数名：MathML 会写成 <mi>sin</mi>，直出会被当成三个变量相乘。
  'sin': r'\sin', 'cos': r'\cos', 'tan': r'\tan', 'cot': r'\cot',
  'sec': r'\sec', 'csc': r'\csc', 'log': r'\log', 'ln': r'\ln',
  'exp': r'\exp', 'lim': r'\lim', 'max': r'\max', 'min': r'\min',
  'sup': r'\sup', 'inf': r'\inf', 'det': r'\det', 'gcd': r'\gcd',
  // 希腊字母
  'α': r'\alpha', 'β': r'\beta', 'γ': r'\gamma', 'δ': r'\delta',
  'ε': r'\epsilon', 'ζ': r'\zeta', 'η': r'\eta', 'θ': r'\theta',
  'ι': r'\iota', 'κ': r'\kappa', 'λ': r'\lambda', 'μ': r'\mu',
  'ν': r'\nu', 'ξ': r'\xi', 'π': r'\pi', 'ρ': r'\rho',
  'σ': r'\sigma', 'τ': r'\tau', 'υ': r'\upsilon', 'φ': r'\phi',
  'χ': r'\chi', 'ψ': r'\psi', 'ω': r'\omega',
  'Γ': r'\Gamma', 'Δ': r'\Delta', 'Θ': r'\Theta', 'Λ': r'\Lambda',
  'Ξ': r'\Xi', 'Π': r'\Pi', 'Σ': r'\Sigma', 'Φ': r'\Phi',
  'Ψ': r'\Psi', 'Ω': r'\Omega',
};
