// Os valores gravados espelham `DownloadJobStage::as_str` do Desktop.
enum DownloadJobStage {
  queued('queued', 'Na fila'),
  validatingSource('validating_source', 'Validando origem'),
  downloadingTempVideo('downloading_temp_video', 'Baixando vídeo temporário'),
  convertingAudio('converting_audio', 'Convertendo áudio'),
  cleaningTempVideo('cleaning_temp_video', 'Apagando vídeo temporário'),
  completed('completed', 'Concluído'),
  cancelled('cancelled', 'Cancelado'),
  failed('failed', 'Falhou');

  const DownloadJobStage(this.storedValue, this.label);

  final String storedValue;
  final String label;

  bool get isTerminal =>
      this == completed || this == cancelled || this == failed;

  static DownloadJobStage parseStoredValue(String raw) {
    for (final stage in values) {
      if (stage.storedValue == raw) return stage;
    }
    throw FormatException('Estágio de download inválido no banco: $raw');
  }
}
