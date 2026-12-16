# Riverpod Provider Audit — T-PERF-02

Generated: 2026-12-15T13:00:03.187167
Total providers: 43

| Provider ID | Type | File | Line | AutoDispose | Family | KeepAlive | CacheTime | StaleTime | Dependencies | Eager | Classification |
|-------------|------|------|------|-------------|--------|-----------|-----------|-----------|--------------|-------|----------------|
| syncEngineProvider | Provider | lib/domain/providers/core_providers.dart | 16 | ✗ | ✗ | ✗ | — | — |  | ✓ | CRÍTICO (eager) |
| profileRepositoryProvider | Provider | lib/domain/providers/core_providers.dart | 24 | ✗ | ✗ | ✗ | — | — |  | ✓ | CRÍTICO (eager) |
| localUserIdProvider | StreamProvider | lib/domain/providers/core_providers.dart | 32 | ✓ | ✗ | ✗ | — | — |  | ✗ | CRÍTICO (eager) |
| currentLocalUserIdProvider | Provider | lib/domain/providers/core_providers.dart | 39 | ✗ | ✗ | ✗ | — | — |  | ✗ | CRÍTICO (eager) |
| settingsProvider | FutureProvider | lib/domain/providers/core_providers.dart | 87 | ✓ | ✗ | ✗ | — | — |  | ✗ | CRÍTICO (eager) |
| appDatabaseProvider | Provider | lib/domain/providers/core_providers.dart | 8 | ✗ | ✗ | ✗ | — | — |  | ✓ | CRÍTICO (eager) |
| analyticsProvider | Provider | lib/domain/providers/analytics_providers.dart | 25 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| analyticsEnabledProvider | Provider | lib/domain/providers/analytics_providers.dart | 36 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| customExercisesProvider | FutureProvider | lib/domain/providers/catalog_providers.dart | 34 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| catalogRepositoryProvider | Provider | lib/domain/providers/catalog_providers.dart | 8 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| customExerciseRepositoryProvider | Provider | lib/domain/providers/catalog_providers.dart | 15 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| exerciseCatalogProvider | FutureProvider | lib/domain/providers/catalog_providers.dart | 25 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| exerciseFilterOptionsProvider | FutureProvider | lib/domain/providers/catalog_providers.dart | 43 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| exerciseSearchProvider | FutureProvider | lib/domain/providers/catalog_providers.dart | 52 | ✗ | ✓ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| consentServiceProvider | Provider | lib/domain/providers/consent_providers.dart | 27 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| consentRepositoryProvider | Provider | lib/domain/providers/consent_providers.dart | 11 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| consentStateProvider | StateProvider | lib/domain/providers/consent_providers.dart | 39 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| allConsentsProvider | StreamProvider | lib/domain/providers/consent_providers.dart | 46 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| unitSystemProvider | Provider | lib/domain/providers/core_providers.dart | 101 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| fatigueRepositoryProvider | Provider | lib/domain/providers/fatigue_providers.dart | 10 | ✗ | ✗ | ✗ | — | — |  | ✓ | NO CRÍTICO (lazy) |
| fatigueHistoryProvider | StreamProvider | lib/domain/providers/fatigue_providers.dart | 19 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| volumeChartProvider | FutureProvider | lib/domain/providers/fatigue_providers.dart | 29 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| fatiguePanelProvider | StreamProvider | lib/domain/providers/fatigue_providers.dart | 39 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| fatigueTrendProvider | Provider | lib/domain/providers/fatigue_providers.dart | 47 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| notificationPlatformProvider | Provider | lib/domain/providers/notification_providers.dart | 5 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| notificationServiceImplProvider | Provider | lib/domain/providers/notification_providers.dart | 9 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| notificationServiceProvider | Provider | lib/domain/providers/notification_providers.dart | 17 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| onboardingStateProvider | StateProvider | lib/domain/providers/onboarding_providers.dart | 29 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| canContinueFromTermsProvider | Provider | lib/domain/providers/onboarding_providers.dart | 22 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| onboardingAnalyticsEnabledProvider | StateProvider | lib/domain/providers/onboarding_providers.dart | 19 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| onboardingPrivacyAcceptedProvider | StateProvider | lib/domain/providers/onboarding_providers.dart | 13 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| onboardingCompleteProvider | StateProvider | lib/domain/providers/onboarding_providers.dart | 5 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| onboardingStepProvider | StateProvider | lib/domain/providers/onboarding_providers.dart | 9 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| onboardingTermsAcceptedProvider | StateProvider | lib/domain/providers/onboarding_providers.dart | 12 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| onboardingNotificationPermissionProvider | StateProvider | lib/domain/providers/onboarding_providers.dart | 16 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| privacyServiceProvider | Provider | lib/domain/providers/privacy_providers.dart | 10 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| syncStatusProvider | StreamProvider | lib/domain/providers/sync_providers.dart | 7 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| syncStateProvider | StateProvider | lib/domain/providers/sync_providers.dart | 16 | ✓ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| filteredTemplatesProvider | FutureProvider | lib/domain/providers/template_providers.dart | 30 | ✗ | ✓ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| routineTemplatesProvider | Provider | lib/domain/providers/template_providers.dart | 22 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| routineRepositoryProvider | Provider | lib/domain/providers/template_providers.dart | 14 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| templateRepositoryProvider | Provider | lib/domain/providers/template_providers.dart | 7 | ✗ | ✗ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |
| templateDetailProvider | FutureProvider | lib/domain/providers/template_providers.dart | 46 | ✗ | ✓ | ✗ | — | — |  | ✗ | NO CRÍTICO (lazy) |

## Summary by Classification

### CRÍTICO (eager) — 6 providers
- **syncEngineProvider** (Provider) — lib/domain/providers/core_providers.dart:16
- **profileRepositoryProvider** (Provider) — lib/domain/providers/core_providers.dart:24
- **localUserIdProvider** (StreamProvider) — lib/domain/providers/core_providers.dart:32
- **currentLocalUserIdProvider** (Provider) — lib/domain/providers/core_providers.dart:39
- **settingsProvider** (FutureProvider) — lib/domain/providers/core_providers.dart:87
- **appDatabaseProvider** (Provider) — lib/domain/providers/core_providers.dart:8

### NO CRÍTICO (lazy) — 37 providers
- **analyticsProvider** (Provider) — lib/domain/providers/analytics_providers.dart:25
- **analyticsEnabledProvider** (Provider) — lib/domain/providers/analytics_providers.dart:36
- **customExercisesProvider** (FutureProvider) — lib/domain/providers/catalog_providers.dart:34
- **catalogRepositoryProvider** (Provider) — lib/domain/providers/catalog_providers.dart:8
- **customExerciseRepositoryProvider** (Provider) — lib/domain/providers/catalog_providers.dart:15
- **exerciseCatalogProvider** (FutureProvider) — lib/domain/providers/catalog_providers.dart:25
- **exerciseFilterOptionsProvider** (FutureProvider) — lib/domain/providers/catalog_providers.dart:43
- **exerciseSearchProvider** (FutureProvider) — lib/domain/providers/catalog_providers.dart:52
- **consentServiceProvider** (Provider) — lib/domain/providers/consent_providers.dart:27
- **consentRepositoryProvider** (Provider) — lib/domain/providers/consent_providers.dart:11
- **consentStateProvider** (StateProvider) — lib/domain/providers/consent_providers.dart:39
- **allConsentsProvider** (StreamProvider) — lib/domain/providers/consent_providers.dart:46
- **unitSystemProvider** (Provider) — lib/domain/providers/core_providers.dart:101
- **fatigueRepositoryProvider** (Provider) — lib/domain/providers/fatigue_providers.dart:10
- **fatigueHistoryProvider** (StreamProvider) — lib/domain/providers/fatigue_providers.dart:19
- **volumeChartProvider** (FutureProvider) — lib/domain/providers/fatigue_providers.dart:29
- **fatiguePanelProvider** (StreamProvider) — lib/domain/providers/fatigue_providers.dart:39
- **fatigueTrendProvider** (Provider) — lib/domain/providers/fatigue_providers.dart:47
- **notificationPlatformProvider** (Provider) — lib/domain/providers/notification_providers.dart:5
- **notificationServiceImplProvider** (Provider) — lib/domain/providers/notification_providers.dart:9
- **notificationServiceProvider** (Provider) — lib/domain/providers/notification_providers.dart:17
- **onboardingStateProvider** (StateProvider) — lib/domain/providers/onboarding_providers.dart:29
- **canContinueFromTermsProvider** (Provider) — lib/domain/providers/onboarding_providers.dart:22
- **onboardingAnalyticsEnabledProvider** (StateProvider) — lib/domain/providers/onboarding_providers.dart:19
- **onboardingPrivacyAcceptedProvider** (StateProvider) — lib/domain/providers/onboarding_providers.dart:13
- **onboardingCompleteProvider** (StateProvider) — lib/domain/providers/onboarding_providers.dart:5
- **onboardingStepProvider** (StateProvider) — lib/domain/providers/onboarding_providers.dart:9
- **onboardingTermsAcceptedProvider** (StateProvider) — lib/domain/providers/onboarding_providers.dart:12
- **onboardingNotificationPermissionProvider** (StateProvider) — lib/domain/providers/onboarding_providers.dart:16
- **privacyServiceProvider** (Provider) — lib/domain/providers/privacy_providers.dart:10
- **syncStatusProvider** (StreamProvider) — lib/domain/providers/sync_providers.dart:7
- **syncStateProvider** (StateProvider) — lib/domain/providers/sync_providers.dart:16
- **filteredTemplatesProvider** (FutureProvider) — lib/domain/providers/template_providers.dart:30
- **routineTemplatesProvider** (Provider) — lib/domain/providers/template_providers.dart:22
- **routineRepositoryProvider** (Provider) — lib/domain/providers/template_providers.dart:14
- **templateRepositoryProvider** (Provider) — lib/domain/providers/template_providers.dart:7
- **templateDetailProvider** (FutureProvider) — lib/domain/providers/template_providers.dart:46
