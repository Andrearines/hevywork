import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/data/local/database.dart';
import 'package:hevywork/data/repositories/template_repository.dart';
import 'package:hevywork/domain/providers/routine_providers.dart'
    show routineRepositoryProvider;

/// Provider for the template repository instance.
final templateRepositoryProvider = Provider<TemplateRepository>((ref) {
  throw UnimplementedError(
    'templateRepositoryProvider must be overridden with a concrete TemplateRepository instance',
  );
});

/// Provider for community templates (spec 010).
/// Lazy-loaded with autoDispose; disposed when no listeners.
final routineTemplatesProvider =
    FutureProvider.autoDispose<List<CommunityTemplate>>((ref) {
      final repository = ref.watch(templateRepositoryProvider);
      return repository.cachedTemplates();
    });

/// Provider for filtered community templates.
/// Lazy-loaded with autoDispose; disposed when no listeners.
final filteredTemplatesProvider = FutureProvider.family
    .autoDispose<
      List<CommunityTemplate>,
      ({String query, String? category, String? level})
    >((ref, params) {
      final repository = ref.watch(templateRepositoryProvider);
      return repository
          .watchTemplates(
            query: params.query,
            category: params.category,
            level: params.level,
          )
          .first;
    });

/// Provider for template detail.
final templateDetailProvider = FutureProvider.family
    .autoDispose<TemplateDetail?, String>((ref, id) {
      final repository = ref.watch(templateRepositoryProvider);
      return repository.detail(id);
    });
