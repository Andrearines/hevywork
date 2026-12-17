import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/local/database.dart';
import '../../domain/media.dart';
import '../theme/colors.dart';

String exerciseHeroTag(String exerciseId) => 'hero-exercise-$exerciseId';

String exerciseHeroNameTag(String exerciseId) =>
    'hero-exercise-name-$exerciseId';

bool _prefersReducedMotion(BuildContext context) =>
    MediaQuery.of(context).disableAnimations;

class ExerciseHero extends StatelessWidget {
  final String tag;
  final Widget child;

  const ExerciseHero({super.key, required this.tag, required this.child});

  @override
  Widget build(BuildContext context) {
    return HeroMode(
      enabled: !_prefersReducedMotion(context),
      child: Hero(
        tag: tag,
        curve: Curves.easeInOutCubic,
        reverseCurve: Curves.easeInOutCubic,
        child: child,
      ),
    );
  }
}

class ExerciseThumb extends StatelessWidget {
  final Exercise exercise;
  final double size;
  final double radius;
  final bool hero;

  const ExerciseThumb({
    super.key,
    required this.exercise,
    this.size = 48,
    this.radius = 8,
    this.hero = false,
  });

  @override
  Widget build(BuildContext context) {
    final imagePath = exercise.imagePath;
    final cacheSize = (size * MediaQuery.of(context).devicePixelRatio).round();

    final thumb = RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          width: size,
          height: size,
          child: imagePath == null
              ? const ThumbFallback()
              : exercise.origin == 'custom'
              ? Image.file(
                  File(imagePath),
                  fit: BoxFit.cover,
                  cacheWidth: cacheSize,
                  cacheHeight: cacheSize,
                  errorBuilder: (_, _, _) => const ThumbFallback(),
                )
              : Image.asset(
                  thumbAsset(imagePath),
                  fit: BoxFit.cover,
                  cacheWidth: cacheSize,
                  cacheHeight: cacheSize,
                  errorBuilder: (_, _, _) => const ThumbFallback(),
                ),
        ),
      ),
    );

    if (!hero) return thumb;
    return ExerciseHero(tag: exerciseHeroTag(exercise.id), child: thumb);
  }
}

class ThumbFallback extends StatelessWidget {
  final double radius;

  const ThumbFallback({super.key, this.radius = 8});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: kSurfaceContainerHighest,
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.fitness_center,
        size: 20,
        color: kOnSurfaceVariant,
      ),
    );
  }
}
