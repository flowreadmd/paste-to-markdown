/// 语言标识归一表与缩进对照表（`docs/research/02-code-normalization.md`、`docs/research/03-language-indent.md`）。
///
/// 内置硬编码表 + 运行时探测兜底：表命中就用表，没有则退回调用方给的 `tabWidth`。
/// 别名集合以 highlight.js 的 `aliases` 为数据源；**未命中一律留空，不猜语言**。
library;

enum IndentStyle { space, tab }

class LanguageIndent {
  const LanguageIndent(this.style, this.size);

  final IndentStyle style;

  /// Tab 风格的语言没有宽度概念，记 null。
  final int? size;
}

/// 围栏语言标签别名 → 归一名。
const langAlias = <String, String>{
  'py': 'python',
  'python3': 'python',
  'sh': 'shell',
  'bash': 'shell',
  'zsh': 'shell',
  'console': 'shell',
  'shell-session': 'shell',
  'js': 'javascript',
  'jsx': 'javascript',
  'node': 'javascript',
  'ts': 'typescript',
  'tsx': 'typescript',
  'yml': 'yaml',
  'md': 'markdown',
  'objc': 'objective-c',
  'objectivec': 'objective-c',
  'c++': 'cpp',
  'cc': 'cpp',
  'h': 'c',
  'cs': 'csharp',
  'c#': 'csharp',
  'golang': 'go',
  'rs': 'rust',
  'kt': 'kotlin',
  'rb': 'ruby',
  'pl': 'perl',
  'ps1': 'powershell',
  'dockerfile': 'docker',
  'make': 'makefile',
  'gnumakefile': 'makefile',
  'patch': 'diff',
  'plaintext': 'text',
  'txt': 'text',
  'tex': 'latex',
};

const languageIndents = <String, LanguageIndent>{
  'python': LanguageIndent(IndentStyle.space, 4),
  'dart': LanguageIndent(IndentStyle.space, 2),
  'go': LanguageIndent(IndentStyle.tab, null),
  'rust': LanguageIndent(IndentStyle.space, 4),
  'java': LanguageIndent(IndentStyle.space, 4),
  'kotlin': LanguageIndent(IndentStyle.space, 4),
  'swift': LanguageIndent(IndentStyle.space, 4),
  'objective-c': LanguageIndent(IndentStyle.space, 4),
  'c': LanguageIndent(IndentStyle.space, 4),
  'cpp': LanguageIndent(IndentStyle.space, 4),
  'csharp': LanguageIndent(IndentStyle.space, 4),
  'javascript': LanguageIndent(IndentStyle.space, 2),
  'typescript': LanguageIndent(IndentStyle.space, 2),
  'json': LanguageIndent(IndentStyle.space, 2),
  'html': LanguageIndent(IndentStyle.space, 2),
  'css': LanguageIndent(IndentStyle.space, 2),
  'scss': LanguageIndent(IndentStyle.space, 2),
  'yaml': LanguageIndent(IndentStyle.space, 2),
  'toml': LanguageIndent(IndentStyle.space, 2),
  'xml': LanguageIndent(IndentStyle.space, 2),
  'ruby': LanguageIndent(IndentStyle.space, 2),
  'php': LanguageIndent(IndentStyle.space, 4),
  'shell': LanguageIndent(IndentStyle.space, 2),
  'lua': LanguageIndent(IndentStyle.space, 2),
  'elixir': LanguageIndent(IndentStyle.space, 2),
  'haskell': LanguageIndent(IndentStyle.space, 2),
  'scala': LanguageIndent(IndentStyle.space, 2),
  'sql': LanguageIndent(IndentStyle.space, 2),
  'makefile': LanguageIndent(IndentStyle.tab, null),
  'markdown': LanguageIndent(IndentStyle.space, 2),
  'diff': LanguageIndent(IndentStyle.tab, null),
  'vue': LanguageIndent(IndentStyle.space, 2),
  'svelte': LanguageIndent(IndentStyle.space, 2),
  'terraform': LanguageIndent(IndentStyle.space, 2),
};

/// 缩进宽度社区分裂的语言：只查块内是否自相矛盾，不按表判对错。
const splitConventionLanguages = <String>{'c', 'cpp', 'java', 'shell'};

/// 归一语言标识。未命中返回 null —— 宁可没有语言标签，也不猜。
String? normalizeLanguage(String? hint) {
  if (hint == null) return null;
  final key = hint.trim().toLowerCase();
  if (key.isEmpty) return null;
  final resolved = langAlias[key] ?? key;
  // `text` 是「明确表示没有语言」，等价于未知。
  return resolved == 'text' ? null : resolved;
}
