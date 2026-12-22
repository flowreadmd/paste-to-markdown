import 'dart:io';
import 'package:dunote_parser/dunote_parser.dart';

// Uses the same public API as web/bridge.dart; no clipboard or browser is needed.
void main(List<String> args) {
  if (args.isNotEmpty && (args.length != 1 || args.single != '--write')) {
    stderr.writeln('Usage: examples/verify.dart [--write]');
    exitCode = 64;
    return;
  }
  final input = File.fromUri(Platform.script.resolve('handoff.html'));
  final output = File.fromUri(Platform.script.resolve('handoff.md'));
  final result = purifyHtml(input.readAsStringSync());
  if (args.contains('--write')) {
    output.writeAsStringSync(result.markdown);
    stdout.writeln('Generated handoff.md with purifyHtml.');
    return;
  }
  final expected = output.readAsStringSync().replaceAll('\r\n', '\n');
  if (result.markdown.replaceAll('\r\n', '\n') != expected) {
    stderr.writeln('FAIL handoff.md differs from the parser output.');
    stderr.write(result.markdown);
    exitCode = 1;
    return;
  }
  // Plain-text input is a separate path; it cannot recreate HTML structure.
  final plain = purifyPlainText('Project handoff');
  if (plain.markdown != 'Project handoff\n') {
    stderr.writeln('FAIL plain-text example changed.');
    exitCode = 1;
    return;
  }
  stdout.writeln('PASS handoff.html -> handoff.md; plain text stays plain.');
}
