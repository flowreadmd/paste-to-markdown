/// 来源识别（SPEC §5.2）。
///
/// 判定完全由规则表里的指纹驱动，代码不认识任何具体平台 —— 加一个来源等于加一段
/// JSON。**识别失败一律走 `generic`，不阻断流程**（SPEC §5.2 原文）：认错来源只是
/// 少几条专属修正，认不出来就报错才是真的挡住用户。
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' show parseFragment;

import 'default_rules.dart';
import 'source_rules.dart';

class SourceDetection {
  const SourceDetection({required this.rules, required this.matched});

  final SourceRules rules;

  /// 命中的指纹。为空说明是兜底进来的，不是真认出来的 —— 黄金用例要断言这个区别，
  /// 否则「指纹全是占位、所有用例都走 generic」也能一路绿灯。
  final List<String> matched;

  String get source => rules.source;
  bool get isFallback => matched.isEmpty;
}

/// 在已解析的 DOM 上判定来源。
///
/// 必须在 Sanitizer **之前**调用：指纹靠的正是 `class` / `data-*` / 容器结构，
/// 清洗过的 DOM 上一条都命中不了。
SourceDetection detectSource(Node root, {RuleSet? rules}) {
  final ruleSet = rules ?? defaultRules;
  SourceRules? best;
  var bestMatched = const <String>[];

  for (final candidate in ruleSet.sources) {
    if (candidate.source == 'generic') continue; // 兜底不参与竞争
    final matched = [
      for (final fingerprint in candidate.fingerprints)
        if (selectAny(root, fingerprint)) fingerprint,
    ];
    // 命中条数多的胜出；打平时保留先出现的，规则表的顺序就是优先级。
    if (matched.length > bestMatched.length) {
      best = candidate;
      bestMatched = matched;
    }
  }

  if (best == null) {
    return SourceDetection(rules: ruleSet.generic, matched: const []);
  }
  return SourceDetection(rules: best, matched: bestMatched);
}

SourceDetection detectSourceFromHtml(String html, {RuleSet? rules}) =>
    detectSource(parseFragment(html), rules: rules);
