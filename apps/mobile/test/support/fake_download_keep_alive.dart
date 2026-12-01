import 'dart:async';

import 'package:argy/services/download_keep_alive_port.dart';

class FakeDownloadKeepAlive implements DownloadKeepAlivePort {
  final List<String> calls = [];
  Completer<void>? holdGate;
  Object? holdError;

  @override
  Future<void> hold({required String title, required String text}) async {
    await holdGate?.future;
    calls.add('hold: $text');
    if (holdError case final Object error) throw error;
  }

  @override
  Future<void> release() async => calls.add('release');
}
