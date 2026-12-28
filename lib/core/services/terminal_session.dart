import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:xterm/xterm.dart';

import 'linux_bridge.dart';

/// One shell per installed container, independent of page and desktop lifetime.
class TerminalSession extends ChangeNotifier {
  TerminalSession(this._bridge, this.id, {bool lowMemory = false})
      : _lines = lowMemory ? 600 : 2000;
  final int _lines;
  final LinuxBridge _bridge;
  final String id;
  late Terminal screen = Terminal(maxLines: _lines);
  Pty? _pty;
  bool starting = false;
  bool root = false;
  bool _disposed = false;
  bool _closing = false;
  bool get closing => _closing;
  bool get running => _pty != null;
  String? message;

  Future<void> start({bool asRoot = false}) async {
    if (starting || running || _disposed || _closing) return;
    starting = true;
    root = asRoot;
    message = null;
    notifyListeners();
    try {
      final config = await _bridge.terminalConfig(id, root);
      if (_disposed || _closing) return;
      screen = Terminal(maxLines: _lines);
      final process =
          _bridge.openPty(config, screen.viewHeight, screen.viewWidth);
      _pty = process;
      screen.onOutput = send;
      screen.onResize = (cols, rows, _, __) {
        if (rows > 0 && cols > 0) _pty?.resize(rows, cols);
      };
      process.output
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(screen.write);
      process.exitCode.then((code) {
        _pty = null;
        screen.onOutput = null;
        screen.onResize = null;
        message = code == 0 || _closing ? null : 'Shell exited ($code)';
        if (!_disposed) notifyListeners();
      });
    } catch (error) {
      message = 'Could not open shell. $error';
    } finally {
      starting = false;
      if (!_disposed) notifyListeners();
    }
  }

  void send(String text) => _pty?.write(utf8.encode(text));

  Future<void> quit() async {
    if (_closing || !running) return;
    try {
      await closeForRemoval();
    } finally {
      _closing = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> closeForRemoval() async {
    _closing = true;
    if (!_disposed) notifyListeners();
    final process = _pty;
    if (process == null) {
      _closing = false;
      if (!_disposed) notifyListeners();
      return;
    }
    try {
      try {
        process.kill(ProcessSignal.sigterm);
        await process.exitCode.timeout(const Duration(seconds: 2));
      } on TimeoutException {
        // Unpack loops like dpkg ignore SIGTERM; escalate to SIGKILL.
        process.kill(ProcessSignal.sigkill);
        await process.exitCode.timeout(const Duration(seconds: 2));
      }
    } on Object {
      _closing = false;
      if (!_disposed) notifyListeners();
      rethrow;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pty?.kill();
    super.dispose();
  }
}
