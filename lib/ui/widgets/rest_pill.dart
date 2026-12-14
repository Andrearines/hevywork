import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../../domain/rest_timer.dart';

/// Animated rest timer pill for live workout exercise cards and summary strip.
///
/// Shows countdown with controls while running/paused, transitions to "LISTO"
/// state with accent color + scale animation when done. Uses local
/// `AnimatedContainer` + `AnimatedScale` to avoid parent rebuilds.
/// Respects `prefersReducedMotion` for immediate state changes.
class RestTimerPill extends StatefulWidget {
  final RestTimer rest;
  final ValueListenable<DateTime> now;
  final String? exerciseName;
  final String? workoutExerciseId;
  final void Function(int deltaSeconds)? onAdjust;
  final VoidCallback? onToggle;
  final VoidCallback? onSkip;

  const RestTimerPill({
    super.key,
    required this.rest,
    required this.now,
    this.exerciseName,
    this.workoutExerciseId,
    this.onAdjust,
    this.onToggle,
    this.onSkip,
  });

  @override
  State<RestTimerPill> createState() => _RestTimerPillState();
}

class _RestTimerPillState extends State<RestTimerPill>
    with SingleTickerProviderStateMixin {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final suffix = widget.workoutExerciseId == null ? '' : '-${widget.workoutExerciseId}';
    final adjust = widget.onAdjust ?? (_) {};
    final toggle = widget.onToggle ?? () {};
    final skip = widget.onSkip ?? () {};
    final duration = reduceMotion ? Duration.zero : const Duration(milliseconds: 180);

    return RepaintBoundary(
      child: ValueListenableBuilder<DateTime>(
        valueListenable: widget.now,
        builder: (context, now, _) {
          final phase = widget.rest.phaseAt(now);
          final paused = phase == RestTimerPhase.paused;
          final done = phase == RestTimerPhase.done;
          final title = done ? 'LISTO' : 'DESCANSO';
          final label = widget.exerciseName == null ? title : '$title · ${widget.exerciseName}';
          final remaining = widget.rest.remainingAt(now);

          return AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: done ? kPrimary.withValues(alpha: 0.12) : kSurfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border: done
                  ? Border.all(color: kPrimary.withValues(alpha: 0.3), width: 1)
                  : null,
            ),
            child: AnimatedScale(
              scale: done ? 1.05 : 1.0,
              duration: duration,
              curve: Curves.easeOutCubic,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(
                        done
                            ? Icons.check_circle_outline_rounded
                            : Icons.hourglass_bottom_rounded,
                        size: 20,
                        color: done ? kPrimary : kSecondary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontSize: 10,
                                color: kOnSurfaceVariant,
                                letterSpacing: 0.6,
                              ),
                            ),
                            if (paused)
                              Text(
                                'EN PAUSA',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: kSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatRest(remaining),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 16,
                          color: done ? kPrimary : kOnSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (done)
                    Align(
                      alignment: Alignment.centerRight,
                      child: _restAction(
                        icon: Icons.close_rounded,
                        tooltip: 'Quitar aviso',
                        key: Key('rest-clear$suffix'),
                        onTap: skip,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _restAction(
                          icon: Icons.remove_rounded,
                          tooltip: 'Ajustar −15 s',
                          key: Key('rest-minus$suffix'),
                          onTap: () => adjust(-15),
                        ),
                        _restAction(
                          icon: paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                          tooltip: paused ? 'Reanudar descanso' : 'Pausar descanso',
                          key: Key('rest-pause$suffix'),
                          onTap: toggle,
                        ),
                        _restAction(
                          icon: Icons.add_rounded,
                          tooltip: 'Ajustar +15 s',
                          key: Key('rest-plus$suffix'),
                          onTap: () => adjust(15),
                        ),
                        Tooltip(
                          message: 'Ajustar +30 s',
                          child: Material(
                            color: kSurfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: Key('rest-card-add30$suffix'),
                              onTap: () => adjust(30),
                              child: SizedBox(
                                height: 44,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  child: Center(
                                    child: Text(
                                      '+30 s',
                                      style: theme.textTheme.labelMedium?.copyWith(
                                        fontSize: 12,
                                        color: kOnSurface,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        _restAction(
                          icon: Icons.skip_next_rounded,
                          tooltip: 'Saltar descanso',
                          key: Key('rest-skip$suffix'),
                          onTap: skip,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _formatRest(Duration remaining) {
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _restAction({
    required IconData icon,
    required String tooltip,
    required Key key,
    required VoidCallback onTap,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 20, color: kOnSurfaceVariant),
      visualDensity: VisualDensity.standard,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      style: IconButton.styleFrom(
        backgroundColor: kSurfaceContainerHighest,
        shape: const StadiumBorder(),
      ),
    );
  }
}

/// Bottom sticky rest pill for the workout-level timer (kept for backward compatibility).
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
    final reduceMotion = MediaQuery.of(context).disableAnimations;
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
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 450),
                  opacity: reduceMotion ? 1 : (pingOn ? 1 : 0.35),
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