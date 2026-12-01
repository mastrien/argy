/// Mantém o app vivo fora da tela enquanto há downloads.
abstract interface class DownloadKeepAlivePort {
  /// Pode ser chamado de novo para atualizar o aviso. Falhas são lançadas como
  /// `ArgyBackgroundExecutionError`.
  Future<void> hold({required String title, required String text});

  Future<void> release();
}
