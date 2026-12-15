/// 内联样式读取（Sanitizer 之前专用）。
///
/// `StructureInference` 靠 `font-size` 推断标题，adapter 靠 `margin-left` 还原列表
/// 层级 —— 两边都要读 `style` 属性，所以放在一处。
///
/// **只读 `style` 属性**：外链 CSS 复制不过来，`class` 的含义也无从得知。
library;

import 'package:html/dom.dart';

/// 取 [element] 的 `style` 里 [property] 的值（小写，去空白），没有则 null。
String? styleDeclaration(Element element, String property) {
  final style = element.attributes['style'];
  if (style == null) return null;
  for (final part in style.split(';')) {
    final colon = part.indexOf(':');
    if (colon < 0) continue;
    if (part.substring(0, colon).trim().toLowerCase() != property) continue;
    final value = part.substring(colon + 1).trim().toLowerCase();
    if (value.isNotEmpty) return value;
  }
  return null;
}

/// 换算成 px。
///
/// 只为了互相比较，所以相对单位一律按 16px 基准算，不追 em 的层层继承 ——
/// 真按继承算需要一棵完整的样式树，而我们手上只有零散的内联样式。
double? cssLengthPx(String? raw) {
  if (raw == null) return null;
  final match = _lengthPattern.firstMatch(raw);
  if (match == null) return null;
  final value = double.tryParse(match.group(1)!);
  if (value == null || value <= 0) return null;
  switch (match.group(2)) {
    case 'pt':
      return value * 4 / 3;
    case 'em':
    case 'rem':
      return value * 16;
    case '%':
      return value * 16 / 100;
    default:
      return value;
  }
}

final _lengthPattern = RegExp(r'^(\d+(?:\.\d+)?)\s*(px|pt|em|rem|%)?$');
