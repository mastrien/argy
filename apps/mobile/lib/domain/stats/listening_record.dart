import '../media/media_category.dart';
import '../media/media_source_provider.dart';

/// Tempo ouvido de uma faixa num dia. Título, autor, origem e categoria são os
/// da época: o registro sobrevive à exclusão da mídia.
final class ListeningRecord {
  const ListeningRecord({
    required this.day,
    required this.mediaId,
    required this.title,
    required this.author,
    required this.provider,
    required this.category,
    required this.listenedMs,
  });

  /// `AAAA-MM-DD`, no fuso do aparelho.
  final String day;
  final String mediaId;
  final String title;
  final String author;
  final MediaSourceProvider provider;
  final MediaCategory category;
  final int listenedMs;
}

String dayKeyOf(DateTime moment) =>
    '${moment.year.toString().padLeft(4, '0')}-'
    '${moment.month.toString().padLeft(2, '0')}-'
    '${moment.day.toString().padLeft(2, '0')}';
