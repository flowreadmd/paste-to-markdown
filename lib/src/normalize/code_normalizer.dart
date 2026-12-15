/// 代码块规范化（A 类）—— SPEC §5.4(9)。
///
/// 纯函数、无 IO、可黄金测试。**边界：不做格式化**（不重排缩进层级、不断行、不补
/// 分号、不动括号位置）。理由是纯 Dart 没有可靠的多语言 formatter，而笔记工具静默
/// 重写代码会破坏「复制出去还能直接跑」。
///
/// A 类规则顺序不可交换，尤其是：行号剔除（4）必须早于 dedent（7），否则
/// `9` 与 `10` 的宽度差会毒化公共前缀计算。
///
/// **B 类「可疑项」整套已撤销**（任务 28ej，产品负责人 2026-09-03：「这个功能很鸡肋…
/// 不需要给用户提示。没必要」）：原先这里还产出五种告警（全角标点 / 缩进宽度不一致 /
/// Tab 空格混用 / 疑似软换行截断 / bidi 控制符），阅读态在代码块上方显示一条提示条。
/// 撤掉的是**告警与提示**，A 类那几条改写一个都没动 —— bidi 控制符照旧删（规则 2b），
/// 只是不再为此弹一句话。
library;

import 'indent.dart';
import 'language_indent.dart';

class CodeNormalizeResult {
  const CodeNormalizeResult({required this.code, required this.language});

  final String code;

  /// 归一后的语言标识，未知则 null。
  final String? language;
}

/// Trojan Source（CVE-2021-42574）的 9 个 bidi 控制符。
const _bidiControls = {
  0x202A, 0x202B, 0x202C, 0x202D, 0x202E, // LRE RLE PDF LRO RLO
  0x2066, 0x2067, 0x2068, 0x2069, // LRI RLI FSI PDI
  0x200E, 0x200F, // LRM RLM
};

/// 无语义、删掉即可的不可见字符。
///
/// **U+200C / U+200D 不在此列** —— 它们是 Unicode `Join_Control`，在印地语系、
/// 阿拉伯语系文本和 emoji ZWJ 组合序列里承载语义。
const _zeroWidthToDrop = {0x200B, 0xFEFF};

/// 归一为普通空格的异常空白（参照 ESLint `no-irregular-whitespace`）。
const _irregularSpaces = {
  0x000B, 0x000C, 0x0085, 0x00A0, 0x1680, 0x180E,
  0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008,
  0x2009, 0x200A, 0x202F, 0x205F, 0x3000,
};

/// Unicode 的行分隔符：它们在 JS 里是真的换行，归一成空格会把语句粘在一起。
const _lineSeparators = {0x2028, 0x2029};

CodeNormalizeResult normalizeCode(
  String raw, {
  String? langHint,
  int tabWidth = 4,
}) {
  final language = normalizeLanguage(langHint);

  // 语言未知时只做 1 / 2 / 2b / 3 / 6（`docs/03` 硬安全规则 5）：
  // 猜错的代价远大于少做一步。同样的谨慎适用于「有标签但缩进约定未知」的语言 ——
  // `language` 仍如实保留（高亮要用），但不拿默认 tabWidth 去动它的缩进。
  final unknownIndent = !languageIndents.containsKey(language);
  final skipTabExpand = unknownIndent ||
      language == 'makefile' ||
      language == 'markdown' ||
      language == 'go' ||
      language == 'diff';
  final skipDedent = unknownIndent ||
      language == 'markdown' ||
      language == 'go' ||
      language == 'diff';

  var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n'); // 规则 1

  text = _dropCodePoints(text, _zeroWidthToDrop); // 规则 2
  // 规则 2b：Trojan Source（CVE-2021-42574）那几个 bidi 控制符一律删掉。**删是安全
  // 措施，与提示无关** —— 28ej 撤掉的是那条提示条，不是这一刀。原文仍在 .dunote/raw/。
  text = _dropCodePoints(text, _bidiControls);

  text = _mapCodePoints(text); // 规则 3
  text = _stripLineNumbers(text); // 规则 4

  final effectiveTabWidth = languageIndents[language]?.size ?? tabWidth;
  if (!skipTabExpand) {
    text = _expandLeadingTabs(text, effectiveTabWidth); // 规则 5
  }

  text = text
      .split('\n')
      .map((line) => line.replaceFirst(RegExp(r'[ \t]+$'), ''))
      .join('\n'); // 规则 6

  if (!skipDedent) text = dedent(text); // 规则 7
  text = _trimBlankEdges(text); // 规则 8

  return CodeNormalizeResult(code: text, language: language);
}

String _dropCodePoints(String text, Set<int> drop) {
  if (!text.runes.any(drop.contains)) return text;
  return String.fromCharCodes(text.runes.where((r) => !drop.contains(r)));
}

/// 规则 3：异常空白 → 普通空格；U+2028 / U+2029 → 换行。
///
/// 行分隔符不能并入空格：JS 里它们是真换行，压成空格会把两条语句粘成一行。
String _mapCodePoints(String text) {
  return String.fromCharCodes(text.runes.map((r) {
    if (_irregularSpaces.contains(r)) return 0x20;
    if (_lineSeparators.contains(r)) return 0x0A;
    return r;
  }));
}

/// `12 | code` / `12: code` / `12 code` 三种行号槽。
///
/// 前瞻 `(?=[ \t|:]|$)` 是必需的：没有它，`1. 第一步` 这种有序列表和 `12abc` 这种
/// 标识符都会被当成行号剥掉首列。只吃行号后的**一个**空白，剩下的属于代码缩进。
final _lineNumberPattern = RegExp(r'^[ \t]*(\d+)(?=[ \t|:]|$)([ \t]*[|:])?[ \t]?');

/// 规则 4：剔除粘贴时带进来的行号列。
///
/// 判定极保守：非空行至少两行、**每一行都命中**、且行号严格逐 1 递增。任一条不满足
/// 就整块放过 —— 误删代码首列比留下行号严重得多。
String _stripLineNumbers(String text) {
  final lines = text.split('\n');
  final indexed = <int>[];
  int? previous;

  for (var i = 0; i < lines.length; i++) {
    if (lines[i].trim().isEmpty) continue;
    final match = _lineNumberPattern.firstMatch(lines[i]);
    if (match == null) return text;
    final number = int.parse(match.group(1)!);
    if (previous != null && number != previous + 1) return text;
    previous = number;
    indexed.add(i);
  }
  if (indexed.length < 2) return text;

  for (final i in indexed) {
    lines[i] = lines[i].replaceFirst(_lineNumberPattern, '');
  }
  return lines.join('\n');
}

/// 规则 5：把**行首**缩进区的 Tab 按 Tab 位展开成空格。
///
/// 只动缩进区：行内的 Tab（对齐注释、字符串字面量里的 `\t` 实体字符）保持原样。
String _expandLeadingTabs(String text, int width) {
  final w = width <= 0 ? 4 : width;
  return text.split('\n').map((line) {
    var i = 0;
    var column = 0;
    final out = StringBuffer();
    while (i < line.length && (line[i] == ' ' || line[i] == '\t')) {
      if (line[i] == '\t') {
        final advance = w - (column % w);
        out.write(' ' * advance);
        column += advance;
      } else {
        out.write(' ');
        column++;
      }
      i++;
    }
    out.write(line.substring(i));
    return out.toString();
  }).join('\n');
}

/// 规则 8：去掉首尾的空行（块内空行保留）。
String _trimBlankEdges(String text) {
  final lines = text.split('\n');
  var start = 0;
  var end = lines.length;
  while (start < end && lines[start].trim().isEmpty) {
    start++;
  }
  while (end > start && lines[end - 1].trim().isEmpty) {
    end--;
  }
  return lines.sublist(start, end).join('\n');
}
