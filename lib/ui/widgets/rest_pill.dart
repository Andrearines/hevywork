import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../../domain/rest_timer.dart';

class RestPill extends StatelessWidget {
  final RestTimer rest;
  final ValueListenable<DateTime> now;
  final VoidCallback onAdjustThirty;
  final String Function(Duration) formatRest;

  const RestPill({
    super.key,
    required this.rest,
    required this.now,
    required this.onAdjustThirty,
    required this.formatRest,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ValueListenableBuilder<DateTime>(
        valueListenable: now,
        builder: (context, now, _) {
          final phase = rest.phaseAt(now);
          if (phase != RestTimerPhase.running && phase != RestTimerPhase.paused) {
            return const SizedBox.shrink();
          }

          final paused = phase == RestTimerPhase.paused;
          final label = paused ? 'EN PAUSA' : 'DESCANSO ACTIVO';
          final pingOn = now.millisecondsSinceEpoch ~/ 1000 % 2 == 0;
          final theme = Theme.of(context);

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: kSurfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: kSurfaceContainerLowest),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 450),
                  opacity: pingOn ? 1 : 0.35,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: kPrimary,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox(width: 10, height: 10),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: kSecondary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  formatRest(rest.remainingAt(now)),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 16,
                    color: kOnSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Ajustar +30 s',
                  child: Material(
                    color: kSurfaceBright,
                    shape: const StadiumBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const Key('rest-add30'),
                      onTap: onAdjustThirty,
                      child: SizedBox(
                        height: 44,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Center(
                            child: Text(
                              '+30 s',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontSize: 12,
                                color: kPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}