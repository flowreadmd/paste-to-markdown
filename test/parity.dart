import 'dart:convert';
import 'dart:io';
import 'package:dunote_parser/dunote_parser.dart';

void main() {
  final cases = <String>[
    '<h1>A title</h1><p>A <b>word</b></p>',
    '<pre><code class="language-js">const a = 1;</code></pre>',
    '<table><tr><th>Name</th></tr><tr><td>Flow</td></tr></table>',
    '<ul><li>甲</li><li>乙</li></ul>',
    '<p><a href="https://example.org">Example</a></p>',
    '<p>🌱 ⼀</p>',
  ];
  stdout.write(jsonEncode({
    for (final html in cases) html: purifyHtml(html).markdown,
  }));
}
