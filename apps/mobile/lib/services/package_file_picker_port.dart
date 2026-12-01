abstract interface class PackageFilePickerPort {
  /// Caminho local de uma cópia do `.zip` escolhido (o seletor do Android
  /// copia o arquivo para o cache do app), ou `null` se o usuário desistiu.
  /// Quem recebe o caminho apaga a cópia depois de usar.
  Future<String?> pickPackageZip();
}
