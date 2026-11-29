import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../domain/media/media_category.dart';
import '../../domain/media/media_cover_source.dart';
import '../theme/argy_smooth_palette.dart';

enum MediaCoverSize {
  xs(32),
  sm(36),
  md(44),
  lg(180);

  const MediaCoverSize(this.dimension);

  final double dimension;
}

class MediaCoverThumbnail extends StatelessWidget {
  const MediaCoverThumbnail({
    required this.title,
    required this.category,
    this.coverArtPath,
    this.size = MediaCoverSize.md,
    super.key,
  });

  final String title;
  final MediaCategory category;
  final String? coverArtPath;
  final MediaCoverSize size;

  @override
  Widget build(BuildContext context) {
    final palette = ArgySmoothPalette.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size.dimension / 4),
      child: Container(
        width: size.dimension,
        height: size.dimension,
        color: palette.brand.withValues(alpha: 0.15),
        child: _buildCover(palette),
      ),
    );
  }

  Widget _buildCover(ArgySmoothPalette palette) {
    final fallback = Icon(
      category == MediaCategory.podcast ? LucideIcons.mic : LucideIcons.disc3,
      size: size.dimension * 0.45,
      color: palette.brandInk,
    );
    final ImageProvider<Object>? image = switch (resolveMediaCoverSource(
      coverArtPath,
    )) {
      null => null,
      NetworkCoverSource(:final url) => NetworkImage(url),
      LocalFileCoverSource(:final path) => FileImage(File(path)),
    };
    if (image == null) return fallback;
    return Image(
      image: image,
      fit: BoxFit.cover,
      semanticLabel: 'Capa de $title',
      errorBuilder: (context, error, stackTrace) => fallback,
    );
  }
}
