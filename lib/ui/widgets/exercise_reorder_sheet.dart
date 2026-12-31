import 'package:flutter/material.dart';

import '../../data/local/database.dart';
import '../layout/screen_breakpoints.dart';
import '../theme/colors.dart';
import 'exercise_thumb.dart';

class ExerciseReorderItem {
  const ExerciseReorderItem({
    required this.id,
    required this.name,
    required this.subtitle,
    this.exercise,
  });

  final String id;
  final String name;
  final String subtitle;
  final Exercise? exercise;
}

Future<List<String>?> showExerciseReorderSheet(
  BuildContext context, {
  required List<ExerciseReorderItem> items,
  String title = 'Ordenar ejercicios',
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _ExerciseReorderSheet(
      items: items,
      title: title,
    ),
  );
}

class _ExerciseReorderSheet extends StatefulWidget {
  const _ExerciseReorderSheet({required this.items, required this.title});

  final List<ExerciseReorderItem> items;
  final String title;

  @override
  State<_ExerciseReorderSheet> createState() => _ExerciseReorderSheetState();
}

class _ExerciseReorderSheetState extends State<_ExerciseReorderSheet> {
  late final List<ExerciseReorderItem> _items = [...widget.items];

  void _move(int from, int to) {
    if (to < 0 || to >= _items.length || from == to) return;
    setState(() {
      final item = _items.removeAt(from);
      _items.insert(to, item);
    });
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      final item = _items.removeAt(oldIndex);
      _items.insert(newIndex, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: kContentMaxWidth,
          maxHeight: maxHeight,
        ),
        child: Container(
          decoration: const BoxDecoration(
            color: kSurfaceContainer,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            border: Border(
              top: BorderSide(color: kSurfaceContainerHighest),
              left: BorderSide(color: kSurfaceContainerHighest),
              right: BorderSide(color: kSurfaceContainerHighest),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: kSurfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: textTheme.titleMedium?.copyWith(
                                color: kOnSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Arrastra o usa las flechas para cambiar el orden',
                              style: textTheme.labelSmall?.copyWith(
                                color: kOnSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cerrar',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close,
                          size: 20,
                          color: kOnSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: kSurfaceContainerHighest),
                Flexible(
                  child: ReorderableListView.builder(
                    shrinkWrap: true,
                    buildDefaultDragHandles: false,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: _items.length,
                    onReorderItem: _onReorder,
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      return Container(
                        key: ValueKey('reorder-item-${item.id}'),
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: kSurfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: kSurfaceContainerHighest),
                        ),
                        child: Row(
                          children: [
                            ReorderableDragStartListener(
                              index: index,
                              child: const Padding(
                                padding: EdgeInsets.only(right: 8),
                                child: Icon(
                                  Icons.drag_indicator,
                                  size: 20,
                                  color: kOnSurfaceVariant,
                                ),
                              ),
                            ),
                            Container(
                              width: 24,
                              height: 24,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: kSurfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${index + 1}',
                                style: textTheme.labelSmall?.copyWith(
                                  color: kPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            if (item.exercise != null) ...[
                              const SizedBox(width: 10),
                              ExerciseThumb(exercise: item.exercise!, size: 36),
                            ],
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: kOnSurface,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  Text(
                                    item.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: textTheme.labelSmall?.copyWith(
                                      color: kOnSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              key: ValueKey('reorder-up-${item.id}'),
                              tooltip: 'Subir',
                              onPressed: index == 0
                                  ? null
                                  : () => _move(index, index - 1),
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.keyboard_arrow_up,
                                size: 20,
                              ),
                              color: kOnSurface,
                              disabledColor: kSurfaceContainerHighest,
                            ),
                            IconButton(
                              key: ValueKey('reorder-down-${item.id}'),
                              tooltip: 'Bajar',
                              onPressed: index == _items.length - 1
                                  ? null
                                  : () => _move(index, index + 1),
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.keyboard_arrow_down,
                                size: 20,
                              ),
                              color: kOnSurface,
                              disabledColor: kSurfaceContainerHighest,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const Divider(height: 1, color: kSurfaceContainerHighest),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: kSurfaceContainerHigh,
                              foregroundColor: kOnSurface,
                              side: const BorderSide(
                                color: kSurfaceContainerHighest,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text('Cancelar'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: FilledButton.icon(
                            key: const Key('reorder-save'),
                            onPressed: () => Navigator.of(context).pop([
                              for (final item in _items) item.id,
                            ]),
                            style: FilledButton.styleFrom(
                              backgroundColor: kPrimary,
                              foregroundColor: kOnPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.check, size: 18),
                            label: const Text('Guardar orden'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
