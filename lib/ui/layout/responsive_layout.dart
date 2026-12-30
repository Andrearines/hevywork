import 'package:flutter/material.dart';

import 'screen_breakpoints.dart';

enum ResponsiveWidthMode {
  workspace,
  reading,
  full,
}

class ResponsiveContainer extends StatelessWidget {
  const ResponsiveContainer({
    super.key,
    required this.child,
    this.mode = ResponsiveWidthMode.workspace,
    this.maxWidth,
    this.padding,
    this.applyHorizontalMargin = false,
  });

  final Widget child;
  final ResponsiveWidthMode mode;
  final double? maxWidth;
  final EdgeInsetsGeometry? padding;
  final bool applyHorizontalMargin;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final sizeClass = windowSizeClassOf(width);
    final resolvedMaxWidth =
        maxWidth ??
        switch (mode) {
          ResponsiveWidthMode.workspace => kWideContentMaxWidth,
          ResponsiveWidthMode.reading => kReadingMaxWidth,
          ResponsiveWidthMode.full => double.infinity,
        };

    Widget content = child;
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    } else if (applyHorizontalMargin) {
      content = Padding(
        padding: EdgeInsets.symmetric(horizontal: adaptiveMarginOf(sizeClass)),
        child: content,
      );
    }

    if (!resolvedMaxWidth.isFinite) return content;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: resolvedMaxWidth),
        child: content,
      ),
    );
  }
}

class ResponsiveTwoPane extends StatelessWidget {
  const ResponsiveTwoPane({
    super.key,
    required this.primary,
    required this.secondary,
    this.breakpoint = kExpandedBreakpoint,
    this.primaryFlex = 1,
    this.secondaryFlex = 1,
    this.gutter,
    this.verticalSpacing,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });

  final Widget primary;
  final Widget secondary;
  final double breakpoint;
  final int primaryFlex;
  final int secondaryFlex;
  final double? gutter;
  final double? verticalSpacing;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final sizeClass = windowSizeClassOf(available);
        final resolvedGutter = gutter ?? adaptiveGutterOf(sizeClass);

        if (available >= breakpoint) {
          return Row(
            crossAxisAlignment: crossAxisAlignment,
            children: [
              Expanded(flex: primaryFlex, child: primary),
              SizedBox(width: resolvedGutter),
              Expanded(flex: secondaryFlex, child: secondary),
            ],
          );
        }

        final spacing = verticalSpacing ?? resolvedGutter;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            primary,
            SizedBox(height: spacing),
            secondary,
          ],
        );
      },
    );
  }
}

class ResponsiveBentoGrid extends StatelessWidget {
  const ResponsiveBentoGrid({
    super.key,
    required this.children,
    this.compactColumns = 1,
    this.mediumColumns = 2,
    this.expandedColumns = 2,
    this.largeColumns = 3,
    this.gutter,
    this.runSpacing,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });

  final List<Widget> children;
  final int compactColumns;
  final int mediumColumns;
  final int expandedColumns;
  final int largeColumns;
  final double? gutter;
  final double? runSpacing;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final sizeClass = windowSizeClassOf(available);
        final columns = switch (sizeClass) {
          WindowSizeClass.compact => compactColumns,
          WindowSizeClass.medium => mediumColumns,
          WindowSizeClass.expanded => expandedColumns,
          WindowSizeClass.large => largeColumns,
        }.clamp(1, 4);
        final gap = gutter ?? adaptiveGutterOf(sizeClass);
        final rowGap = runSpacing ?? gap;

        if (columns == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: rowGap),
                children[i],
              ],
            ],
          );
        }

        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += columns) {
          final slice = children.skip(i).take(columns).toList();
          if (rows.isNotEmpty) rows.add(SizedBox(height: rowGap));
          rows.add(
            Row(
              crossAxisAlignment: crossAxisAlignment,
              children: [
                for (var col = 0; col < columns; col++) ...[
                  if (col > 0) SizedBox(width: gap),
                  Expanded(
                    child: col < slice.length
                        ? slice[col]
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: rows,
        );
      },
    );
  }
}
