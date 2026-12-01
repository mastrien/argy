import 'media_category.dart';
import 'media_item.dart';

/// Filtro em memória da seleção de faixas: título ou autor, sem diferenciar
/// maiúsculas, e opcionalmente só uma categoria.
List<MediaItem> filterMediaTracks(
  List<MediaItem> items, {
  String query = '',
  MediaCategory? category,
}) {
  final needle = query.trim().toLowerCase();
  return [
    for (final item in items)
      if ((category == null || item.category == category) &&
          (needle.isEmpty ||
              item.title.toLowerCase().contains(needle) ||
              item.author.toLowerCase().contains(needle)))
        item,
  ];
}
