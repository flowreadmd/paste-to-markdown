/// Source-specific selectors for HTML clipboard fragments.
library;

import 'source_rules.dart';

/// 解析好的默认规则表。规则是常量，解析一次就够。
final defaultRules = RuleSet.parse(defaultRulesJson);

const defaultRulesJson = '''
[
  {
    "source": "feishu",
    "fingerprints": [
      "[data-lark-html-role=root]",
      "[data-docx-has-block-data]",
      ".lark-record-clipboard",
      ".ace-line",
      ".heraAdit-renderContainer"
    ],
    "drop_selectors": [
      ".block-paste-placeholder",
      ".image-wrapper-sizer",
      ".readTimeAndTag",
      ".ud__tabs__tab-bar-holder"
    ],
    "code_block": {
      "container": "pre",
      "lang_attr": "data-lark-language"
    },
    "code_normalize": {
      "tab_width": 4,
      "lang_alias": {
        "py": "python", "sh": "shell", "zsh": "shell", "bash": "shell",
        "js": "javascript", "ts": "typescript", "yml": "yaml", "md": "markdown"
      }
    }
  },
  {
    "source": "ai_chat",
    "fingerprints": [
      ".ds-markdown",
      ".ds-markdown-paragraph",
      ".md-code-block",
      ".ds-think-content"
    ],
    "drop_selectors": [],
    "code_block": {
      "container": ".md-code-block",
      "lang_text": ".md-code-block-banner-wrap"
    },
    "code_normalize": {
      "tab_width": 4,
      "lang_alias": {
        "py": "python", "sh": "shell", "zsh": "shell", "bash": "shell",
        "js": "javascript", "jsx": "javascript", "ts": "typescript",
        "tsx": "typescript", "yml": "yaml", "md": "markdown"
      }
    }
  },
  {
    "source": "ku",
    "fingerprints": [
      "[data-morpho-type]",
      "[data-morpho-text]",
      "[data-morpho-content-container]",
      ".mp-paragraph-wrapper",
      ".mp-table-row"
    ],
    "drop_selectors": [
      ".mp-paragraph-block-selection",
      ".mp-table-serialize-flag"
    ],
    "quote_selectors": [
      ".mp-callout-container"
    ],
    "code_normalize": {
      "tab_width": 4,
      "lang_alias": {
        "py": "python", "sh": "shell", "zsh": "shell", "bash": "shell",
        "js": "javascript", "ts": "typescript", "yml": "yaml", "md": "markdown"
      }
    }
  },
  {
    "source": "zeditor",
    "fingerprints": ["[ze-root]", ".copyFromZEditor", ".ze-macro"],
    "drop_selectors": [],
    "code_block": {
      "container": ".ze-macro",
      "lang_attr": "m-languagetype"
    },
    "code_normalize": {
      "tab_width": 4,
      "lang_alias": {
        "py": "python", "sh": "shell", "zsh": "shell", "bash": "shell",
        "js": "javascript", "ts": "typescript", "yml": "yaml", "md": "markdown",
        "objc": "objectivec"
      }
    }
  },
  {
    "source": "generic",
    "fingerprints": [],
    "drop_selectors": [],
    "code_normalize": {
      "tab_width": 4,
      "lang_alias": {
        "py": "python", "sh": "shell", "zsh": "shell", "bash": "shell",
        "js": "javascript", "ts": "typescript", "yml": "yaml", "md": "markdown"
      }
    }
  }
]
''';
