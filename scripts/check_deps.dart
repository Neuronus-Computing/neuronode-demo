// Pre-build prerequisite checker for NeuroNode (public UI demo).
// Run with: dart scripts/check_deps.dart
// Exits 0 if all checks pass, 1 if any fail.

import 'dart:io';

const String _mockDir = 'assets/mock';
const String _windowsDir = 'windows';

void main() {
  var allPassed = true;

  if (Directory(_mockDir).existsSync()) {
    _pass('assets/mock/ found (demo fixtures)');
    final register = File('$_mockDir/register.json');
    final status = File('$_mockDir/status.json');
    if (register.existsSync()) {
      _pass('assets/mock/register.json found');
    } else {
      _fail('assets/mock/register.json missing');
      allPassed = false;
    }
    if (status.existsSync()) {
      _pass('assets/mock/status.json found');
    } else {
      _fail('assets/mock/status.json missing');
      allPassed = false;
    }
  } else {
    _fail('assets/mock/ missing — demo fixtures required');
    allPassed = false;
  }

  if (Directory(_windowsDir).existsSync()) {
    _pass('windows/ directory found (Flutter Windows Desktop enabled)');
  } else {
    _fail('windows/ directory not found — run: flutter create . --platforms=windows');
    allPassed = false;
  }

  exitCode = allPassed ? 0 : 1;
  if (allPassed) {
    stdout.writeln('\nAll checks passed.');
  } else {
    stderr.writeln('\nSome checks failed.');
  }
}

void _pass(String message) => stdout.writeln('[PASS] $message');

void _fail(String message) => stderr.writeln('[FAIL] $message');
