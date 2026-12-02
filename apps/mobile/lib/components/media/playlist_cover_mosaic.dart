import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/media/media_category.dart';
import '../../domain/media/media_cover_source.dart';
import '../../domain/media/playlist_summary.dart';
import '../theme/argy_smooth_palette.dart';
import 'media_cover_thumbnail.dart';

class PlaylistCoverMosaic extends StatelessWidget {
  const PlaylistCoverMosaic({
    required this.name,
    required this.covers,
    this.size = MediaCoverSize.md,
    super.key,
  });

  final String name;
  final List<PlaylistCoverTile> covers;
  final MediaCoverSize size;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    final tiles = covers.take(4).toList(growable: false);
    return Semantics(
      label: 'Capa da playlist $name',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size.dimension / 4),
        child: SizedBox(
          width: size.dimension,
          height: size.dimension,
          child: ColoredBox(
            color: palette.brand.withValues(alpha: 0.15),
            child: _buildBody(palette, tiles),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ArgySmoothPalette palette, List<PlaylistCoverTile> tiles) {
    if (tiles.isEmpty) {
      return Center(
        child: Icon(
          LucideIcons.listMusic,
          size: size.dimension * 0.45,
          color: palette.brandInk,
        ),
      );
    }
    if (tiles.length == 1) {
      return _buildTile(palette, tiles.first, iconSize: size.dimension * 0.45);
    }
    return ColoredBox(
      color: palette.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _buildRow(palette, tiles, 0)),
          const SizedBox(height: 1),
          Expanded(child: _buildRow(palette, tiles, 2)),
        ],
      ),
    );
  }

  Widget _buildRow(
    ArgySmoothPalette palette,
    List<PlaylistCoverTile> tiles,
    int startIndex,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _cellAt(palette, tiles, startIndex)),
        const SizedBox(width: 1),
        Expanded(child: _cellAt(palette, tiles, startIndex + 1)),
      ],
    );
  }

  Widget _cellAt(
    ArgySmoothPalette palette,
    List<PlaylistCoverTile> tiles,
    int index,
  ) {
    if (index >= tiles.length) {
      return ColoredBox(color: palette.brand.withValues(alpha: 0.08));
    }
    return _buildTile(palette, tiles[index], iconSize: size.dimension * 0.24);
  }

  Widget _buildTile(
    ArgySmoothPalette palette,
    PlaylistCoverTile tile, {
    required double iconSize,
  }) {
    final fallback = ColoredBox(
      color: palette.brand.withValues(alpha: 0.15),
      child: Center(
        child: Icon(
          tile.category == MediaCategory.podcast
              ? LucideIcons.mic
              : LucideIcons.disc3,
          size: iconSize,
          color: palette.brandInk,
        ),
      ),
    );
    final ImageProvider<Object>? image = switch (resolveMediaCoverSource(
      tile.coverArtPath,
    )) {
      null => null,
      NetworkCoverSource(:final url) => NetworkImage(url),
      LocalFileCoverSource(:final path) => FileImage(File(path)),
    };
    if (image == null) return fallback;
    return Image(
      image: image,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => fallback,
    );
  }
}
