/// Sanitizer 之前打的结构标记（SPEC §5.3 顺序要求）。
///
/// `class` / `style` / MathML 会被 Sanitizer 剥掉，所以 `StructureInference`、
/// `MathExtractor` 和 adapter 必须先把结论落成 `data-*` 属性 —— 这是唯一能穿过
/// 白名单（`sanitizeHtml(keepDataAttributes: true)`）活到 AST 构建的通道。
library;

/// 值是 `MathExtractor` 产出列表里的下标。
const mathMarkerAttribute = 'data-dunote-math';

/// 值是推断出的标题层级（1~6）。挂在 `<p>` 上，表示「这段其实是标题」。
const inferredHeadingAttribute = 'data-dunote-heading';

/// 值是代码块语言。`<pre>` / `<code>` 的 class 会被剥掉，语言只能靠这个带过来。
const codeLanguageAttribute = 'data-dunote-lang';

/// 值是列表缩进层级。飞书用 `margin-left` 表达层级，adapter 换算成整数层级。
const listIndentAttribute = 'data-dunote-indent';

/// 值是提示块（callout）类型关键字：`note`/`tip`/`important`/`warning`/`caution`。
/// 各来源的 callout 容器（如流 `.mp-callout-container`、Obsidian `div.callout`、
/// GitHub `div.markdown-alert`）在 adapter 里被 lift 成 `<blockquote>` 时，类型落这里
/// 带过 Sanitizer，`html_to_ast` 读进 `QuoteNode.alertType`，emit 成 `> [!TYPE]`。
const calloutTypeAttribute = 'data-dunote-callout';
