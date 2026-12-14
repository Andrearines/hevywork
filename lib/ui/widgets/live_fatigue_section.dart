import 'package:flutter/material.dart';

import '../../data/repositories/fatigue_repository.dart';
import '../../domain/fatigue_trend.dart';
import '../../domain/muscle_fatigue.dart';
import '../../domain/units.dart';
import 'fatigue_trend_chart.dart' as ft;
import 'muscle_map.dart' as mm;
import 'skeleton/error_placeholder.dart';
import 'skeleton/skeleton_chart.dart';
import 'skeleton/skeleton_table.dart';
import 'zone_volume_chart.dart' as zv;
import 'view_toggle.dart';
import '../unit_system_scope.dart' as uis;

export '../../data/repositories/fatigue_repository.dart' show FatiguePanel;

enum FatigueSectionState { expanded, collapsed }

class LiveFatigueSection extends StatefulWidget {
  final FatiguePanel? panel;
  final ValueChanged<FatiguePanel?>? onPanelChanged;
  final FatigueSectionState initialState;
  final bool? showBack;
  final Object? error;
  final VoidCallback? onRetry;

  const LiveFatigueSection({
    super.key,
    this.panel,
    this.onPanelChanged,
    this.initialState = FatigueSectionState.expanded,
    this.showBack,
    this.error,
    this.onRetry,
  });

  @override
  State<LiveFatigueSection> createState() => _LiveFatigueSectionState();
}

class _LiveFatigueSectionState extends State<LiveFatigueSection>
    with AutomaticKeepAliveClientMixin {
  late FatigueSectionState _state = widget.initialState;
  String? _selectedMuscle;
  bool _showBack = false;

  @override
  void initState() {
    super.initState();
    _showBack = widget.showBack ?? false;
  }

  @override
  void didUpdateWidget(covariant LiveFatigueSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showBack != null && widget.showBack != _showBack) {
      _showBack = widget.showBack!;
    }
    _syncSelection();
  }

  void _syncSelection() {
    if (_selectedMuscle == null) return;
    final visible = _showBack ? mm.kBackCanonicals : mm.kFrontCanonicals;
    if (!visible.contains(_selectedMuscle)) {
      _selectedMuscle = null;
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final panel = widget.panel;
    final fatigue = panel?.fatigue ?? const <String, double>{};
    final unitSystem = uis.UnitSystemScope.of(context);

    final isExpanded = _state == FatigueSectionState.expanded;

    final primaryEntry = fatigue.entries.isNotEmpty
        ? fatigue.entries.reduce((a, b) => a.value > b.value ? a : b)
        : null;
    final peakLabel = primaryEntry != null
        ? '${mm.muscleLabel(primaryEntry.key)} (${(primaryEntry.value * 100).round()}%)'
        : 'Sin fatiga';

    final header = InkWell(
      onTap: () {
        setState(() {
          _state = isExpanded
              ? FatigueSectionState.collapsed
              : FatigueSectionState.expanded;
        });
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.max,
            children: [
              Flexible(
                child: Text(
                  isExpanded ? 'Fatiga muscular' : 'Fatiga: $peakLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 8),
              if (isExpanded) ...[
                ViewToggle(
                  showBack: _showBack,
                  onChanged: (value) {
                    setState(() {
                      _showBack = value;
                    });
                    _syncSelection();
                  },
                ),
              ],
              if (!isExpanded) ...[
                ViewToggle(
                  showBack: _showBack,
                  onChanged: (value) {
                    setState(() {
                      _showBack = value;
                    });
                    _syncSelection();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final expandedBody = widget.error != null
        ? SizedBox(
            height: 300,
            child: ErrorPlaceholder(
              message: 'Error cargando fatiga',
              onRetry: widget.onRetry,
            ),
          )
        : panel != null
        ? _ExpandedBody(
            panel: panel,
            selectedMuscle: _selectedMuscle,
            showBack: _showBack,
            unitSystem: unitSystem,
            onMuscleSelected: (muscle) {
              setState(() {
                _selectedMuscle = muscle;
              });
            },
          )
        : _loadingSkeleton();

    final duration = _animationDuration(context);

    return Column(
      children: [
        header,
        if (MediaQuery.of(context).disableAnimations)
          isExpanded ? expandedBody : const SizedBox.shrink()
        else
          AnimatedSize(
            duration: duration,
            child: isExpanded ? expandedBody : const SizedBox.shrink(),
          ),
      ],
    );
  }

  Duration _animationDuration(BuildContext context) {
    return MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 200);
  }

  Widget _loadingSkeleton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        SkeletonFatigueTrendChart(enabled: true, chartHeight: 300),
        const SizedBox(height: 8),
        SkeletonZoneVolumeChart(enabled: true, barCount: 6),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: SkeletonZoneVolumeChart(enabled: true, barCount: 6)),
            const SizedBox(width: 8),
            Expanded(child: SkeletonFatigueTrendChart(enabled: true, chartHeight: 120)),
          ],
        ),
        const SizedBox(height: 16),
        SkeletonTable(
          columns: SkeletonTablePresets.fatigueZones,
          rowCount: 6,
          rowHeight: 48,
          headerHeight: 28,
          enabled: true,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Etiqueta pura para el chip de zona de fatiga (spec 017, D-032).
/// Funciona sin BuildContext, Theme u otro contexto de widget.
/// Exportada para ser probada de forma aislada.
String zoneChipLabel(MuscleZoneStats zone, String unitSystem) {
  if (zone.sets == 0) return 'Sin series';

  final canonical =
      kTargetMuscleAliases[zone.muscle] ??
      kMuscleAliases[zone.muscle] ??
      zone.muscle;
  final muscleName = mm.muscleLabel(canonical);
  final setsText = '${zone.sets} series';
  final volumeKg = formatWeightKg(zone.weeklyVolume, unitSystem);
  final weightUnit = weightUnitOf(unitSystem);
  final volumeText = '$volumeKg $weightUnit';

  return '$muscleName · $setsText · $volumeText';
}

class _ExpandedBody extends StatelessWidget {
  final FatiguePanel panel;
  final String? selectedMuscle;
  final bool showBack;
  final String unitSystem;
  final ValueChanged<String?> onMuscleSelected;

  const _ExpandedBody({
    required this.panel,
    this.selectedMuscle,
    required this.showBack,
    required this.unitSystem,
    required this.onMuscleSelected,
  });

  Duration _animationDuration(BuildContext context) {
    return MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 200);
  }

  @override
  Widget build(BuildContext context) {
    final duration = _animationDuration(context);

    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeInOutCubic,
      switchOutCurve: Curves.easeInOutCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(opacity: animation, child: child);
      },
      layoutBuilder: (currentChild, previousChildren) {
        final children = <Widget>[...previousChildren];
        if (currentChild != null) {
          children.add(currentChild);
        }
        return Stack(fit: StackFit.passthrough, children: children);
      },
      child: _BodyContent(
        key: ValueKey<bool>(showBack),
        fatigue: panel.fatigue,
        zones: panel.zones,
        trend: panel.trend,
        selectedMuscle: selectedMuscle,
        showBack: showBack,
        unitSystem: unitSystem,
        onMuscleSelected: onMuscleSelected,
      ),
    );
  }
}

class _BodyContent extends StatelessWidget {
  final Map<String, double> fatigue;
  final List<MuscleZoneStats> zones;
  final List<FatigueTrendPoint> trend;
  final String? selectedMuscle;
  final bool showBack;
  final String unitSystem;
  final ValueChanged<String?> onMuscleSelected;

  const _BodyContent({
    super.key,
    required this.fatigue,
    required this.zones,
    required this.trend,
    this.selectedMuscle,
    required this.showBack,
    required this.unitSystem,
    required this.onMuscleSelected,
  });

  Widget _chartCrossFade({
    required BuildContext context,
    required bool showFirst,
    required Widget first,
    required Widget second,
  }) {
    if (MediaQuery.of(context).disableAnimations) {
      return showFirst ? first : second;
    }
    return AnimatedCrossFade(
      duration: const Duration(milliseconds: 200),
      firstCurve: Curves.easeInOutCubic,
      secondCurve: Curves.easeInOutCubic,
      crossFadeState: showFirst
          ? CrossFadeState.showFirst
          : CrossFadeState.showSecond,
      firstChild: first,
      secondChild: second,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final muscleMap = mm.MuscleMap(
      fatigue: fatigue,
      showBack: showBack,
      selected: selectedMuscle,
      onMuscleTapped: (muscle) {
        onMuscleSelected(selectedMuscle == muscle ? null : muscle);
      },
    );

    // Zone chips (horizontal scroll)
    Widget zoneChips;
    if (zones.isEmpty) {
      zoneChips = Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Sin series',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    } else {
      zoneChips = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(zones.length, (i) {
            final zone = zones[i];
            final fatigueVal = zone.fatigue;
            final status = zoneStatusOf(fatigueVal);
            final isSelected = selectedMuscle == zone.muscle;
            final color = switch (status) {
              MuscleZoneStatus.high => mm.kFatigueHot,
              MuscleZoneStatus.optimal => mm.kFatigueWarm,
              MuscleZoneStatus.recovering => mm.kFatigueCold,
            };
            final chipText = zoneChipLabel(zone, unitSystem);
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                onTap: () {
                  onMuscleSelected(isSelected ? null : zone.muscle);
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? color.withValues(alpha: 0.35)
                        : color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: isSelected
                        ? Border.all(color: color, width: 1.5)
                        : null,
                  ),
                  child: Text(
                    chipText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isSelected ? Colors.white : color,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      );
    }

    final zoneTable = SkeletonTableCrossFade(
      columns: SkeletonTablePresets.fatigueZones,
      rowCount: 6,
      rowHeight: 48,
      headerHeight: 28,
      isLoading: zones.isEmpty,
      content: _buildZoneTable(zones, unitSystem, theme),
    );

    final volumeChart = _chartCrossFade(
      context: context,
      showFirst: zones.isEmpty,
      first: SkeletonZoneVolumeChart(enabled: true, barCount: 6),
      second: RepaintBoundary(
        child: zv.ZoneVolumeChart(
          zones: zones,
          muscle: selectedMuscle,
          showBack: showBack,
          unitSystem: unitSystem,
        ),
      ),
    );

    final trendChart = _chartCrossFade(
      context: context,
      showFirst: trend.isEmpty,
      first: SkeletonFatigueTrendChart(enabled: true, chartHeight: 120),
      second: RepaintBoundary(
        child: ft.FatigueTrendChart(
          points: trend.map((p) => p.value).toList(),
          muscle: selectedMuscle,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        muscleMap,
        const SizedBox(height: 8),
        zoneChips,
        const SizedBox(height: 16),
        zoneTable,
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: volumeChart),
            const SizedBox(width: 8),
            Expanded(child: trendChart),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildZoneTable(
    List<MuscleZoneStats> zones,
    String unitSystem,
    ThemeData theme,
  ) {
    final headerStyle = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      letterSpacing: 0.66,
    );
    final cellStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurface,
    );
    final statusStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );

    return Column(
      children: [
        // Header row
        SizedBox(
          height: 28,
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text('Zona', style: headerStyle),
                ),
              ),
              Expanded(
                flex: 1,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    'Series',
                    style: headerStyle,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    'Volumen',
                    style: headerStyle,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  'Estado',
                  style: headerStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 32),
            ],
          ),
        ),
        // Data rows
        ...List.generate(zones.length, (i) {
          final zone = zones[i];
          final status = zoneStatusOf(zone.fatigue);
          final statusLabel = zoneStatusLabel(status);
          final statusColor = switch (status) {
            MuscleZoneStatus.high => mm.kFatigueHot,
            MuscleZoneStatus.optimal => mm.kFatigueWarm,
            MuscleZoneStatus.recovering => mm.kFatigueCold,
          };
          final canonical =
              kTargetMuscleAliases[zone.muscle] ??
              kMuscleAliases[zone.muscle] ??
              zone.muscle;
          final muscleName = mm.muscleLabel(canonical);
          final volumeKg = formatWeightKg(zone.weeklyVolume, unitSystem);
          final weightUnit = weightUnitOf(unitSystem);

          return SizedBox(
            height: 48,
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      muscleName,
                      style: cellStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      '${zone.sets}',
                      style: cellStyle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      '$volumeKg $weightUnit',
                      style: cellStyle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusLabel,
                      style: statusStyle?.copyWith(color: statusColor),
                    ),
                  ),
                ),
                const SizedBox(width: 32),
              ],
            ),
          );
        }),
      ],
    );
  }
}