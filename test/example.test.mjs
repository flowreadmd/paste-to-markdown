import {execFileSync} from 'node:child_process';
import {test} from 'node:test';
import assert from 'node:assert/strict';

test('published HTML example matches the real parser and plain text stays plain', () => {
  const output = execFileSync('dart', [
    '--disable-dart-dev', '--packages=.dart_tool/package_config.json', 'examples/verify.dart'
  ], {cwd:new URL('../', import.meta.url), encoding:'utf8'});
  assert.match(output, /PASS handoff\.html -> handoff\.md; plain text stays plain\./);
});
