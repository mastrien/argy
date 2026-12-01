import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_track_filter.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_library_ports.dart';

void main() {
  final tracks = [
    sampleMediaItem('a', title: 'Alegria', author: 'Banda Sol'),
    sampleMediaItem('b', title: 'Brisa', author: 'Marina'),
    sampleMediaItem(
      'c',
      title: 'Conversa ao sol',
      category: MediaCategory.podcast,
    ),
  ];

  List<String> ids({String query = '', MediaCategory? category}) => [
    for (final item in filterMediaTracks(
      tracks,
      query: query,
      category: category,
    ))
      item.id,
  ];

  test('sem filtro devolve tudo na mesma ordem', () {
    expect(ids(), ['a', 'b', 'c']);
    expect(ids(query: '   '), ['a', 'b', 'c']);
  });

  test('busca em título ou autor, sem diferenciar maiúsculas', () {
    expect(ids(query: ' SOL '), ['a', 'c']);
    expect(ids(query: 'marina'), ['b']);
    expect(ids(query: 'nada'), isEmpty);
  });

  test('categoria combina com a busca', () {
    expect(ids(category: MediaCategory.podcast), ['c']);
    expect(ids(query: 'sol', category: MediaCategory.music), ['a']);
  });
}
