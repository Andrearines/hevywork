import 'dart:convert';

import 'package:flutter/material.dart';

import '../layout/responsive_layout.dart';
import '../widgets/hevy_app_bar.dart';

import '../../app/theme/palette.dart' as palette;
import '../../data/local/database.dart';
import '../../data/repositories/catalog_repository.dart';
import '../../domain/custom_exercise.dart';

class ExerciseMuscleEditorView extends StatefulWidget {
  final Exercise exercise;
  final CatalogRepository repository;
  final Future<void> Function()? recalculateDerived;

  const ExerciseMuscleEditorView({
    super.key,
    required this.exercise,
    required this.repository,
    this.recalculateDerived,
  });

  @override
  State<ExerciseMuscleEditorView> createState() =>
      _ExerciseMuscleEditorViewState();
}

class _ExerciseMuscleEditorViewState extends State<ExerciseMuscleEditorView> {
  late Exercise _exercise;
  final _secondaryMuscles = <String>[];
  String? _target;
  bool _loading = true;
  bool _saving = false;
  bool _restoring = false;
  bool _hasOverride = false;
  String? _loadError;
  String? _targetError;
  String? _secondaryError;
  String? _saveError;
  Exercise? _pendingDerivedResult;
  bool _pendingDerivedRestore = false;

  bool get _busy => _saving || _restoring;

  String get _derivedError => _pendingDerivedRestore
      ? 'Se restauraron los músculos, pero no se pudo actualizar la fatiga. Inténtalo de nuevo'
      : 'Los músculos se guardaron, pero no se pudo actualizar la fatiga. Inténtalo de nuevo';

  @override
  void initState() {
    super.initState();
    _exercise = widget.exercise;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
      _saveError = null;
    });
    try {
      final exercise = await widget.repository.exerciseById(_exercise.id);
      if (exercise == null) throw StateError('Ejercicio no disponible');
      final hasOverride = await widget.repository.hasMuscleOverride(
        exercise.id,
      );
      if (!mounted) return;
      setState(() {
        _exercise = exercise;
        _target = exercise.target;
        _secondaryMuscles
          ..clear()
          ..addAll(_decodeSecondary(exercise.secondaryMuscles));
        _hasOverride = hasOverride;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = 'No se pudieron cargar los músculos. Inténtalo de nuevo';
        _loading = false;
      });
    }
  }

  List<String> _decodeSecondary(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.map((value) => '$value').toList();
    } on FormatException {
      return const [];
    }
    return const [];
  }

  Future<void> _recalculateAndClose(Exercise result) async {
    await widget.recalculateDerived?.call();
    if (!mounted) return;
    Navigator.pop(context, result);
  }

  void _discardPendingDerived() {
    _pendingDerivedResult = null;
    _pendingDerivedRestore = false;
  }

  Future<void> _retryDerived() async {
    final result = _pendingDerivedResult;
    if (_busy || result == null) return;
    final restoring = _pendingDerivedRestore;
    setState(() {
      _saving = !restoring;
      _restoring = restoring;
      _saveError = null;
    });
    try {
      await _recalculateAndClose(result);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _restoring = false;
        _saveError = _derivedError;
      });
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    _discardPendingDerived();
    setState(() {
      _saving = true;
      _targetError = null;
      _secondaryError = null;
      _saveError = null;
    });
    try {
      final valid = MuscleSelection(
        target: _target ?? '',
        secondaryMuscles: List.unmodifiable(_secondaryMuscles),
      ).validate();
      final saved = await widget.repository.updateMuscles(
        _exercise.id,
        target: valid.target,
        secondaryMuscles: valid.secondaryMuscles,
      );
      _pendingDerivedResult = saved;
      await _recalculateAndClose(saved);
    } on CustomExerciseValidationException catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.message == 'Selecciona un músculo objetivo conocido') {
          _targetError = error.message;
        } else {
          _secondaryError = error.message;
        }
        _saving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saveError = _pendingDerivedResult == null
            ? 'No se pudo guardar. Inténtalo de nuevo'
            : _derivedError;
        _saving = false;
      });
    }
  }

  Future<void> _restore() async {
    if (_busy || !_hasOverride || _exercise.origin != 'catalog') return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restaurar originales'),
        content: const Text(
          'Se restaurarán los valores originales y solo se revertirá la personalización muscular. El descanso, la imagen y el historial se conservarán.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('muscle-restore-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _discardPendingDerived();
    setState(() {
      _restoring = true;
      _saveError = null;
    });
    try {
      final restored = await widget.repository.restoreMuscles(_exercise.id);
      _pendingDerivedResult = restored;
      _pendingDerivedRestore = true;
      if (mounted) {
        setState(() {
          _exercise = restored;
          _target = restored.target;
          _secondaryMuscles
            ..clear()
            ..addAll(_decodeSecondary(restored.secondaryMuscles));
          _hasOverride = false;
        });
      }
      await _recalculateAndClose(restored);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saveError = _pendingDerivedResult == null
            ? 'No se pudo restaurar. Inténtalo de nuevo'
            : _derivedError;
        _restoring = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: palette.kSurface,
      extendBodyBehindAppBar: true,
      appBar: hevySecondaryAppBar(
        context,
        title: 'Editar músculos',
        leading: IconButton(
          tooltip: 'Volver',
          onPressed: _busy ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
        ),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: hevyAppBarTopPadding(context),
          child: ResponsiveContainer(
            mode: ResponsiveWidthMode.reading,
            child: _buildBody(),
          ),
        ),
      ),
      bottomNavigationBar: _loading || _loadError != null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        key: const Key('muscle-cancel'),
                        onPressed: _busy ? null : () => Navigator.pop(context),
                        child: const Text('Cancelar'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        key: const Key('muscle-save'),
                        onPressed: _busy ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check, size: 18),
                        label: const Text('Guardar'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(key: Key('muscle-loading')),
      );
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              SizedBox(
                height: 44,
                child: OutlinedButton(
                  key: const Key('muscle-retry'),
                  onPressed: _load,
                  child: const Text('Reintentar'),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final targets = <String>{...customExerciseTargets, ?_target}.toList()
      ..sort();
    final secondary = <String>{
      ...customExerciseSecondaryMuscles,
      ..._secondaryMuscles,
    }.toList()..sort();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_hasOverride && _exercise.origin == 'catalog') ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: palette.kSurfaceContainerHighest,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'Personalizado',
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.kOnSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    key: const Key('muscle-restore'),
                    onPressed: _busy ? null : _restore,
                    icon: _restoring
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.restore, size: 18),
                    label: const Text('Restaurar originales'),
                  ),
                ),
                const SizedBox(height: 20),
              ],
              DropdownButtonFormField<String>(
                key: const Key('muscle-target'),
                initialValue: _target,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Objetivo',
                  errorText: _targetError,
                ),
                items: [
                  for (final target in targets)
                    DropdownMenuItem(value: target, child: Text(target)),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        _discardPendingDerived();
                        _target = value;
                        _targetError = null;
                        _saveError = null;
                      }),
              ),
              const SizedBox(height: 20),
              Text(
                'Secundarios (opcional)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final muscle in secondary)
                    FilterChip(
                      key: Key('muscle-secondary-$muscle'),
                      label: Text(muscle.replaceAll(' ', '\u00a0')),
                      selected: _secondaryMuscles.contains(muscle),
                      showCheckmark: false,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: _busy
                          ? null
                          : (selected) => setState(() {
                              _discardPendingDerived();
                              if (selected) {
                                if (!_secondaryMuscles.contains(muscle)) {
                                  _secondaryMuscles.add(muscle);
                                }
                              } else {
                                _secondaryMuscles.remove(muscle);
                              }
                              _secondaryError = null;
                              _saveError = null;
                            }),
                    ),
                ],
              ),
              if (_secondaryError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _secondaryError!,
                    key: const Key('muscle-secondary-error'),
                    style: const TextStyle(color: palette.kError),
                  ),
                ),
              if (_saveError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _saveError!,
                        key: const Key('muscle-save-error'),
                        style: const TextStyle(color: palette.kError),
                      ),
                      if (_pendingDerivedResult != null) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 44,
                          child: OutlinedButton(
                            key: const Key('muscle-derived-retry'),
                            onPressed: _busy ? null : _retryDerived,
                            child: const Text('Reintentar actualización'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
