const int podcastDurationThresholdSeconds = 1200;

enum MediaCategory {
  music,
  podcast;

  static MediaCategory parseStoredValue(String raw) {
    final category = values.asNameMap()[raw];
    if (category == null) {
      throw FormatException('Categoria inválida no banco: $raw');
    }
    return category;
  }
}

MediaCategory classifyMediaCategoryByDuration(int durationSeconds) =>
    durationSeconds > podcastDurationThresholdSeconds
    ? MediaCategory.podcast
    : MediaCategory.music;
