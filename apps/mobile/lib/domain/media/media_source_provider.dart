enum MediaSourceProvider {
  youtube('youtube'),
  googleDrive('google-drive');

  const MediaSourceProvider(this.storedValue);

  final String storedValue;

  static MediaSourceProvider parseStoredValue(String raw) {
    for (final provider in values) {
      if (provider.storedValue == raw) return provider;
    }
    throw FormatException('Provedor de origem inválido no banco: $raw');
  }
}
