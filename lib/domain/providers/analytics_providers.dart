import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/domain/providers/consent_providers.dart';
import 'package:hevywork/domain/services/consent_service.dart';

/// Simple analytics service interface (gated by C-08).
/// Only instantiated if analytics consent is granted.
class AnalyticsService {
  const AnalyticsService();

  /// Log an event (no-op if not consented).
  Future<void> logEvent(String name, {Map<String, dynamic>? parameters}) async {
    // In a real implementation, this would send to an analytics backend
    // Only called if C-08 is granted
  }

  /// Set user property (no-op if not consented).
  Future<void> setUserProperty(String name, String value) async {
    // Only called if C-08 is granted
  }
}

/// Provider for analytics service.
/// Only created if C-08 (analytics consent) is granted.
/// Uses autoDispose to clean up when consent is revoked.
final analyticsProvider = Provider.autoDispose<AnalyticsService?>((ref) {
  final consentAsync = ref.watch(consentStateProvider(ConsentId.analytics));
  return consentAsync.when(
    data: (granted) => granted ? const AnalyticsService() : null,
    loading: () => null,
    error: (_, __) => null,
  );
});

/// Provider for whether analytics is enabled (C-08 granted).
/// Used by UI to conditionally show analytics-related features.
final analyticsEnabledProvider = Provider.autoDispose<bool>((ref) {
  final consentAsync = ref.watch(consentStateProvider(ConsentId.analytics));
  return consentAsync.valueOrNull ?? false;
});
