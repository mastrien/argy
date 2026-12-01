import 'package:flutter/services.dart';

import '../../domain/argy_error.dart';
import '../../services/download_keep_alive_port.dart';

const String downloadKeepAliveChannelName =
    'dev.argy.mobile/download_keep_alive';

/// Contrato com o lado nativo (`DownloadKeepAliveChannel`):
///   hold(title, text) -> inicia ou atualiza o foreground service
///   release -> encerra o serviço
final class MethodChannelDownloadKeepAlive implements DownloadKeepAlivePort {
  MethodChannelDownloadKeepAlive([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel(downloadKeepAliveChannelName);

  final MethodChannel _channel;

  @override
  Future<void> hold({required String title, required String text}) =>
      _invoke('hold', {'title': title, 'text': text});

  @override
  Future<void> release() => _invoke('release');

  Future<void> _invoke(String method, [Map<String, Object?>? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on PlatformException catch (error) {
      throw ArgyBackgroundExecutionError(
        'Falha no serviço de downloads: ${error.message ?? error.code}',
      );
    } on MissingPluginException {
      throw const ArgyBackgroundExecutionError(
        'O serviço de downloads não está disponível.',
      );
    }
  }
}
