import 'package:muscle_mapper/muscle_mapper.dart';

import '../../ui/widgets/muscle_path_cache.dart';

/// Process-wide [MusclePathCache] shared by every [MuscleMap].
///
/// The spec names this a Riverpod `autoDispose` provider, but Riverpod is not a
/// project dependency yet (it arrives with T-RIVER-01). Until then this is a
/// plain, lazily created accessor that disposes through [disposeMusclePathCache].
///
/// The singleton is pinned to the renderer configuration used by `MuscleMap`
/// (`AnatomyGender.male`, `AnatomyStyle.minimal`): the overlay paths must match
/// the anatomy base drawn underneath. A second gender or style would need its
/// own cache keyed by `(gender, style, view)`; today no screen uses another
/// combination.
MusclePathCache get musclePathCache => _musclePathCache;

final MusclePathCache _musclePathCache = MusclePathCache();

/// Releases the cached geometry of every anatomy view.
void disposeMusclePathCache() => _musclePathCache.clear();

/// Exposes the cached path set for [view] without forcing a new parse.
Future<MusclePathSet> musclePathsFor(AnatomyView view) {
  return _musclePathCache.forView(view);
}
