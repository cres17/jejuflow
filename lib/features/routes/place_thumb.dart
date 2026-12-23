import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/colors.dart';
import '../../core/models/spot.dart';
import '../../providers/app_providers.dart';

/// 목록에 놓는 작은 장소 사진. 사진이 없으면 그림글자나 아이콘을 보여 준다.
class PlaceThumb extends StatelessWidget {
  const PlaceThumb({
    super.key,
    required this.url,
    required this.emoji,
    required this.category,
    required this.isMeal,
    this.size = 50,
  });

  final String? url;
  final String emoji;
  final SpotCategory? category;
  final bool isMeal;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: AppColors.surface3,
      child: Center(
        child: emoji.isNotEmpty
            ? Text(
                emoji,
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: size * 0.48),
              )
            : Icon(
                isMeal
                    ? Icons.restaurant_rounded
                    : category == SpotCategory.indoor
                        ? Icons.museum_rounded
                        : Icons.terrain_rounded,
                color: AppColors.text3,
              ),
      ),
    );
    final url = this.url;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28),
        child: SizedBox(
          width: size,
          height: size,
          child: url == null || url.isEmpty
              ? fallback
              : CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  memCacheWidth: 200,
                  placeholder: (_, __) => fallback,
                  errorWidget: (_, __, ___) => fallback,
                ),
        ),
      ),
    );
  }
}

class SpotThumb extends ConsumerWidget {
  const SpotThumb(this.spot, {super.key, this.size = 58});

  final Spot spot;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PlaceThumb(
        url: spot.photoUrl ?? ref.watch(spotPhotoUrlProvider(spot.id)),
        emoji: spot.emoji,
        category: spot.category,
        isMeal: spot.isMeal,
        size: size,
      );
}
