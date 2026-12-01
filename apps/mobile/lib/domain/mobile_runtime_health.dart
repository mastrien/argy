import 'argy_error.dart';

// Espelha `version` do pubspec.yaml (sem o build number); um teste impede divergência.
const String argyMobileAppVersion = '0.2.0';

final class MobileRuntimeHealth {
  const MobileRuntimeHealth._({
    required this.appName,
    required this.appVersion,
  });

  final String appName;
  final String appVersion;
}

MobileRuntimeHealth evaluateMobileRuntimeHealth(String appVersion) {
  final trimmedVersion = appVersion.trim();
  if (trimmedVersion.isEmpty) {
    throw const ArgyInvalidInputError(
      'Versão da aplicação não pode estar vazia.',
    );
  }
  return MobileRuntimeHealth._(appName: 'Argy', appVersion: trimmedVersion);
}
