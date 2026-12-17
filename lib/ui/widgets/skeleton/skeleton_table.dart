import 'package:flutter/material.dart';

import 'error_placeholder.dart';
import 'skeleton_loader.dart';
import 'skeleton_theme.dart';

class SkeletonTable extends StatelessWidget {
  const SkeletonTable({
    super.key,
    required this.columns,
    this.rowCount = 6,
    this.rowHeight = 48,
    this.headerHeight = 28,
    this.enabled = true,
    this.showHeader = true,
    this.columnWidths,
    this.columnSpacing = 8,
    this.trailingWidth = 32,
    this.borderRadius,
  }) : assert(rowCount >= 0),
       assert(rowHeight > 0),
       assert(headerHeight >= 0),
       assert(columnSpacing >= 0),
       assert(trailingWidth >= 0),
       assert(
         columnWidths == null || columnWidths.length == columns.length,
       );

  final List<SkeletonTableColumn> columns;
  final int rowCount;
  final double rowHeight;
  final double headerHeight;
  final bool enabled;
  final bool showHeader;
  final List<double>? columnWidths;
  final double columnSpacing;
  final double trailingWidth;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();

    final theme = SkeletonTheme.of(context);
    final radius = borderRadius ?? theme.borderRadius;

    return Column(
      key: const ValueKey('skeleton-table'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showHeader)
          SizedBox(
            key: const ValueKey('skeleton-table-header'),
            height: headerHeight,
            child: Row(
              children: _buildCells(
                context,
                radius,
                rowIndex: -1,
                cellHeight: headerHeight,
              ),
            ),
          ),
        for (var rowIndex = 0; rowIndex < rowCount; rowIndex++)
          SizedBox(
            key: ValueKey('skeleton-table-row-$rowIndex'),
            height: rowHeight,
            child: Row(
              children: _buildCells(
                context,
                radius,
                rowIndex: rowIndex,
                cellHeight: rowHeight * 0.6,
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _buildCells(
    BuildContext context,
    double radius, {
    required int rowIndex,
    required double cellHeight,
  }) {
    final cells = <Widget>[];
    for (var index = 0; index < columns.length; index++) {
      if (index > 0) cells.add(SizedBox(width: columnSpacing));
      final column = columns[index];
      final width = columnWidths?[index] ?? column.width;
      final cell = Semantics(
        label: 'Cargando ${column.label}',
        child: SkeletonLoader(
          key: ValueKey('skeleton-table-cell-$rowIndex-$index'),
          enabled: true,
          height: cellHeight,
          width: double.infinity,
          borderRadius: radius,
        ),
      );
      cells.add(
        width == null
            ? Expanded(flex: column.flex, child: cell)
            : SizedBox(width: width, child: cell),
      );
    }
    if (trailingWidth > 0) cells.add(SizedBox(width: trailingWidth));
    return cells;
  }
}

class SkeletonTableColumn {
  const SkeletonTableColumn({
    required this.label,
    this.flex = 1,
    this.width,
  }) : assert(flex > 0),
       assert(width == null || width > 0);

  final String label;
  final int flex;
  final double? width;
}

class SkeletonTablePresets {
  static const List<SkeletonTableColumn> fatigueZones = [
    SkeletonTableColumn(label: 'Zona', flex: 3),
    SkeletonTableColumn(label: 'Series', flex: 1),
    SkeletonTableColumn(label: 'Volumen', flex: 2),
    SkeletonTableColumn(label: 'Estado', flex: 2),
  ];

  static const List<SkeletonTableColumn> workoutSets = [
    SkeletonTableColumn(label: 'SET', width: 24),
    SkeletonTableColumn(label: 'PREVIO', flex: 3),
    SkeletonTableColumn(label: 'PESO', flex: 3),
    SkeletonTableColumn(label: 'REPS', flex: 2),
    SkeletonTableColumn(label: 'RIR', flex: 2),
    SkeletonTableColumn(label: 'OK', width: 32),
  ];

  static const List<double> fatigueZonesWidths = [120, 60, 80, 80];
  // workoutSets uses flex for responsive columns; widths are approximate for reference
  static const List<double> workoutSetsWidths = [24, 0, 0, 0, 0, 32];
}

class SkeletonTableCrossFade extends StatelessWidget {
  const SkeletonTableCrossFade({
    super.key,
    required this.columns,
    required this.content,
    this.columnWidths,
    this.rowCount = 6,
    this.rowHeight = 48,
    this.headerHeight = 28,
    this.columnSpacing = 8,
    this.trailingWidth = 32,
    this.showHeader = true,
    this.isLoading = false,
    this.error,
    this.onRetry,
    this.errorMessage = 'Error cargando datos',
  });

  final List<SkeletonTableColumn> columns;
  final Widget content;
  final List<double>? columnWidths;
  final int rowCount;
  final double rowHeight;
  final double headerHeight;
  final double columnSpacing;
  final double trailingWidth;
  final bool showHeader;
  final bool isLoading;
  final Object? error;
  final VoidCallback? onRetry;
  final String errorMessage;

  double get _reservedHeight =>
      rowHeight * rowCount + (showHeader ? headerHeight : 0);

  Widget _skeleton() {
    return SkeletonTable(
      columns: columns,
      columnWidths: columnWidths,
      rowCount: rowCount,
      rowHeight: rowHeight,
      headerHeight: headerHeight,
      columnSpacing: columnSpacing,
      trailingWidth: trailingWidth,
      showHeader: showHeader,
    );
  }

  Widget _secondChild() {
    if (error == null) return content;
    return SizedBox(
      key: const ValueKey('skeleton-table-error-space'),
      height: _reservedHeight,
      child: ErrorPlaceholder(message: errorMessage, onRetry: onRetry),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      return isLoading ? _skeleton() : _secondChild();
    }

    return AnimatedCrossFade(
      duration: const Duration(milliseconds: 200),
      firstCurve: Curves.easeInOutCubic,
      secondCurve: Curves.easeInOutCubic,
      sizeCurve: Curves.easeInOutCubic,
      crossFadeState: isLoading
          ? CrossFadeState.showFirst
          : CrossFadeState.showSecond,
      firstChild: _skeleton(),
      secondChild: _secondChild(),
    );
  }
}
