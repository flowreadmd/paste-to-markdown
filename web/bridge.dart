import 'dart:js_interop';
import 'package:dunote_parser/dunote_parser.dart';

@JS('flowConvert')
external set flowConvert(JSFunction callback);

JSAny? convert(JSString html, JSString text) {
  final raw = html.toDart;
  final plain = text.toDart;
  var result = raw.isEmpty ? purifyPlainText(plain) : purifyHtml(raw);
  if (result.markdown.trim().isEmpty && plain.isNotEmpty) {
    result = purifyPlainText(plain);
  }
  return {'markdown': result.markdown, 'source': result.source, 'lossy': result.isLossy}.jsify();
}

void main() {
  flowConvert = convert.toJS;
}
