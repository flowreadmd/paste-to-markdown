/// Dedent 与缩进探测。
///
/// [dedent] 走 **CPython `textwrap.dedent` 的「公共前缀字符串」语义**：逐行求最长
/// 公共前缀*字符串*，Tab 与空格混排时前缀不匹配即停止。sindresorhus/strip-indent
/// 的「最小缩进长度」语义会把 Tab 切半，是明确的反面参照
/// （`docs/research/02-code-normalization.md`）。
///
/// [detectIndentUnit] 是 sindresorhus/detect-indent 的直方图算法：统计相邻行缩进
/// 差值出现次数，取最高频者作为块内主导缩进单位。用它判 `mixedIndentWidth` 比
/// 「必须是 4 的倍数」误报低得多。
library;

/// 每行的行首空白（不含只有空白的行 —— 它们不参与前缀计算，CPython 同此）。
String _indentOf(String line) {
  var i = 0;
  while (i < line.length && (line[i] == ' ' || line[i] == '\t')) {
    i++;
  }
  return line.substring(0, i);
}

bool _isBlank(String line) => line.trim().isEmpty;

String dedent(String text) {
  final lines = text.split('\n');
  String? prefix;

  for (final line in lines) {
    if (_isBlank(line)) continue;
    final indent = _indentOf(line);
    if (prefix == null) {
      prefix = indent;
      continue;
    }
    // 逐字符求公共前缀：不匹配即截断，绝不按长度切。
    var i = 0;
    final max = prefix.length < indent.length ? prefix.length : indent.length;
    while (i < max && prefix[i] == indent[i]) {
      i++;
    }
    prefix = prefix.substring(0, i);
    if (prefix.isEmpty) break;
  }

  if (prefix == null || prefix.isEmpty) return text;

  return lines
      .map((line) => _isBlank(line) ? line.trim() : line.substring(prefix!.length))
      .join('\n');
}

/// 块内主导缩进单位。返回 null 表示没有足够信息（少于两级缩进）。
///
/// Tab 优先：只要出现 Tab 缩进就按 Tab 计（`\t` 记为单位 1）。
({int amount, bool usesTab})? detectIndentUnit(String text) {
  final lines = text.split('\n').where((l) => !_isBlank(l)).toList();
  if (lines.length < 2) return null;

  final indents = lines.map(_indentOf).toList();
  final usesTab = indents.any((i) => i.contains('\t'));

  // Tab 缩进的宽度就是 Tab 个数；空格缩进按字符数。混排时以 Tab 计，
  // 剩下的空格由 `tabSpaceMixed` 单独告警，不在这里纠缠。
  int width(String indent) =>
      usesTab ? indent.split('\t').length - 1 : indent.length;

  // 相邻行缩进差值的直方图，只统计正向增量（减量是出栈，宽度信息相同）。
  final histogram = <int, int>{};
  for (var i = 1; i < indents.length; i++) {
    final diff = width(indents[i]) - width(indents[i - 1]);
    if (diff > 0) histogram[diff] = (histogram[diff] ?? 0) + 1;
  }
  if (histogram.isEmpty) return null;

  var best = histogram.keys.first;
  for (final entry in histogram.entries) {
    final bestCount = histogram[best]!;
    // 次数相同时取较小的单位：4 和 8 同频时真正的单位是 4。
    if (entry.value > bestCount || (entry.value == bestCount && entry.key < best)) {
      best = entry.key;
    }
  }
  return (amount: best, usesTab: usesTab);
}

/// 供 `mixedIndentWidth` 判定用：返回不是主导单位整数倍的行号（从 1 开始）。
List<int> nonMultipleIndentLines(String text) {
  final unit = detectIndentUnit(text);
  if (unit == null || unit.amount == 0) return const [];

  final lines = text.split('\n');
  final hits = <int>[];
  for (var i = 0; i < lines.length; i++) {
    if (_isBlank(lines[i])) continue;
    final indent = _indentOf(lines[i]);
    final w = unit.usesTab ? indent.split('\t').length - 1 : indent.length;
    if (w % unit.amount != 0) hits.add(i + 1);
  }
  return hits;
}
