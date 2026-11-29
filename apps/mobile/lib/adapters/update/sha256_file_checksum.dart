import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../domain/argy_error.dart';
import '../../services/update_ports.dart';

final class Sha256FileChecksum implements ApkChecksumPort {
  const Sha256FileChecksum();

  @override
  Future<String> sha256Of(String apkPath) async {
    try {
      final digest = await sha256.bind(File(apkPath).openRead()).first;
      return digest.toString();
    } on IOException catch (error) {
      throw ArgyUpdateError('Não foi possível ler o APK baixado: $error');
    }
  }
}
