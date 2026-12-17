import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../data/local/database.dart';
import '../theme/colors.dart';
import 'exercise_thumb.dart';

class ExerciseList extends StatefulWidget {
  final List<Exercise> exercises;
  final ScrollController scrollController;
  final bool loadingMore;
  final ValueChanged<Exercise> onExerciseTap;
  final ValueChanged<int>? onItemBuilt;

  const ExerciseList({
    super.key,
    required this.exercises,
    required this.scrollController,
    required this.loadingMore,
    required this.onExerciseTap,
    this.onItemBuilt,
  });

  @override
  State<ExerciseList> createState() => _ExerciseListState();
}

class _ExerciseListState extends State<ExerciseList> {
  final ValueNotifier<({int first, int last})> _visibleRange = ValueNotifier((
    first: 0,
    last: -1,
  ));
  final Map<int, _ExerciseListItemState> _items = {};
  bool _visibilityUpdateScheduled = false;

  bool _shouldKeepAlive(int index) {
    final range = _visibleRange.value;
    return range.first <= range.last &&
        index >= range.first - 2 &&
        index <= range.last + 2;
  }

  void _registerItem(_ExerciseListItemState item) {
    _items[item.widget.index] = item;
    _scheduleVisibilityUpdate();
  }

  void _unregisterItem(_ExerciseListItemState item, [int? index]) {
    final itemIndex = index ?? item.widget.index;
    if (_items[itemIndex] == item) {
      _items.remove(itemIndex);
    }
  }

  void _scheduleVisibilityUpdate() {
    if (_visibilityUpdateScheduled || !mounted) return;
    _visibilityUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _visibilityUpdateScheduled = false;
      if (!mounted) return;
      var first = widget.exercises.length;
      var last = -1;
      for (final item in _items.values) {
        if (!item._isVisible) continue;
        final index = item.widget.index;
        if (index < first) first = index;
        if (index > last) last = index;
      }
      final next = (first: first, last: last);
      if (_visibleRange.value != next) {
        _visibleRange.value = next;
      }
    });
  }

  bool _onScrollNotification(ScrollNotification notification) {
    _scheduleVisibilityUpdate();
    return false;
  }

  @override
  void didUpdateWidget(covariant ExerciseList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercises != widget.exercises) {
      _scheduleVisibilityUpdate();
    }
  }

  @override
  void dispose() {
    _visibleRange.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: ListView.builder(
        controller: widget.scrollController,
        cacheExtent: 500.0,
        addAutomaticKeepAlives: true,
        addRepaintBoundaries: false,
        itemCount: widget.exercises.length + 1,
        itemBuilder: (context, index) {
          if (index == widget.exercises.length) {
            return widget.loadingMore
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                : const SizedBox(height: 16);
          }
          final exercise = widget.exercises[index];
          return ExerciseListItem._(
            this,
            key: ValueKey('catalog-exercise-${exercise.id}'),
            exercise: exercise,
            index: index,
            onTap: () => widget.onExerciseTap(exercise),
            onItemBuilt: widget.onItemBuilt,
          );
        },
      ),
    );
  }
}

class ExerciseListItem extends StatefulWidget {
  final Exercise exercise;
  final int index;
  final VoidCallback onTap;
  final ValueChanged<int>? onItemBuilt;
  final _ExerciseListState _listState;

  const ExerciseListItem._(
    this._listState, {
    super.key,
    required this.exercise,
    required this.index,
    required this.onTap,
    this.onItemBuilt,
  });

  @override
  State<ExerciseListItem> createState() => _ExerciseListItemState();
}

class _ExerciseListItemState extends State<ExerciseListItem>
    with AutomaticKeepAliveClientMixin {
  bool _keepAlive = false;

  @override
  bool get wantKeepAlive => _keepAlive;

  bool get _isVisible {
    final item = context.findRenderObject();
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (item is! RenderBox || viewport is! RenderBox) return false;
    if (!item.attached || !viewport.attached) return false;
    if (!item.hasSize || !viewport.hasSize) return false;
    RenderObject? child = item;
    while (child != null) {
      final parentData = child.parentData;
      if (parentData is KeepAliveParentDataMixin) {
        if (parentData.keptAlive) return false;
        break;
      }
      child = child.parent;
    }
    final itemRect = item.localToGlobal(Offset.zero) & item.size;
    final viewportRect = viewport.localToGlobal(Offset.zero) & viewport.size;
    return itemRect.overlaps(viewportRect);
  }

  void _syncKeepAlive() {
    final next = widget._listState._shouldKeepAlive(widget.index);
    if (next == _keepAlive) return;
    _keepAlive = next;
    updateKeepAlive();
  }

  @override
  void initState() {
    super.initState();
    widget._listState._visibleRange.addListener(_syncKeepAlive);
    widget._listState._registerItem(this);
  }

  @override
  void didUpdateWidget(covariant ExerciseListItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget._listState != widget._listState) {
      oldWidget._listState._visibleRange.removeListener(_syncKeepAlive);
      oldWidget._listState._unregisterItem(this, oldWidget.index);
      widget._listState._visibleRange.addListener(_syncKeepAlive);
      widget._listState._registerItem(this);
    } else if (oldWidget.index != widget.index) {
      widget._listState._unregisterItem(this, oldWidget.index);
      widget._listState._registerItem(this);
    }
    _syncKeepAlive();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget._listState._scheduleVisibilityUpdate();
  }

  @override
  void dispose() {
    widget._listState._visibleRange.removeListener(_syncKeepAlive);
    widget._listState._unregisterItem(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    widget.onItemBuilt?.call(widget.index);
    final exercise = widget.exercise;
    return RepaintBoundary(
      child: InkWell(
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              ExerciseThumb(exercise: exercise, hero: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExerciseHero(
                      tag: exerciseHeroNameTag(exercise.id),
                      child: Text(
                        exercise.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: kOnSurface,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${exercise.target} · ${exercise.equipment}'
                      '${exercise.origin == 'custom' ? ' · Personalizado' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: kOnSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: kOutline, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
