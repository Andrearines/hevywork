// Copyright 2026 HevyWork. All rights reserved.
// Riverpod Provider Audit Script — T-PERF-02
// Static analysis + runtime measurement of provider initialization.

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';

/// Provider metadata extracted from source code.
class ProviderInfo {
  final String id;
  final String type; // Provider, StreamProvider, FutureProvider, StateProvider, NotifierProvider, etc.
  final String file;
  final int line;
  final bool isAutoDispose;
  final bool isFamily;
  final bool hasKeepAlive;
  final Duration? cacheTime;
  final Duration? staleTime;
  final List<String> dependsOn; // Other provider IDs this one watches/reads
  final bool isEager; // Overridden in main.dart or used in eager context

  ProviderInfo({
    required this.id,
    required this.type,
    required this.file,
    required this.line,
    required this.isAutoDispose,
    required this.isFamily,
    required this.hasKeepAlive,
    this.cacheTime,
    this.staleTime,
    required this.dependsOn,
    required this.isEager,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'file': file,
    'line': line,
    'autoDispose': isAutoDispose,
    'family': isFamily,
    'keepAlive': hasKeepAlive,
    'cacheTimeMs': cacheTime?.inMilliseconds,
    'staleTimeMs': staleTime?.inMilliseconds,
    'dependsOn': dependsOn,
    'eager': isEager,
    'classification': _classify(),
  };

  String _classify() {
    final criticalProviders = {
      'authStateProvider',
      'currentLocalUserIdProvider',
      'localUserIdProvider',
      'profileProvider',
      'settingsProvider',
      'appDatabaseProvider',
      'syncEngineProvider',
      'profileRepositoryProvider',
    };
    if (criticalProviders.contains(id)) return 'CRÍTICO (eager)';
    return 'NO CRÍTICO (lazy)';
  }
}

/// Simple Dart source parser for Riverpod providers.
class ProviderParser {
  final String content;
  final String filePath;

  ProviderParser(this.content, this.filePath);

  List<ProviderInfo> parse() {
    final providers = <ProviderInfo>[];
    final lines = content.split('\n');

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (_isProviderDeclaration(line)) {
        final provider = _parseProvider(line, i + 1, lines);
        if (provider != null) providers.add(provider);
      }
    }

    return providers;
  }

  bool _isProviderDeclaration(String line) {
    return RegExp(r'^final\s+\w+Provider\s*=').hasMatch(line) ||
        RegExp(
          r'^final\s+\w+\s*=\s*(Provider|StreamProvider|FutureProvider|StateProvider|NotifierProvider|AsyncNotifierProvider)',
        ).hasMatch(line);
  }

  ProviderInfo? _parseProvider(
    String line,
    int lineNum,
    List<String> allLines,
  ) {
    // Extract provider ID
    final idMatch = RegExp(r'^final\s+(\w+)').firstMatch(line);
    if (idMatch == null) return null;
    final id = idMatch.group(1)!;

    // Determine type
    String type = 'Provider';
    if (line.contains('StreamProvider'))
      type = 'StreamProvider';
    else if (line.contains('FutureProvider'))
      type = 'FutureProvider';
    else if (line.contains('StateProvider'))
      type = 'StateProvider';
    else if (line.contains('NotifierProvider'))
      type = 'NotifierProvider';
    else if (line.contains('AsyncNotifierProvider'))
      type = 'AsyncNotifierProvider';
    else if (line.contains('ChangeNotifierProvider'))
      type = 'ChangeNotifierProvider';

    // Check for autoDispose
    final isAutoDispose =
        line.contains('.autoDispose') || line.contains('autoDispose(');

    // Check for family
    final isFamily = line.contains('.family') || line.contains('family(');

    // Check for keepAlive
    final hasKeepAlive = _hasKeepAlive(line, allLines, i: lineNum - 1);

    // Extract cacheTime/staleTime if present
    final cacheTime = _extractDuration(line, 'cacheTime');
    final staleTime = _extractDuration(line, 'staleTime');

    // Extract dependencies (ref.watch/read of other providers)
    final dependsOn = _extractDependencies(allLines, lineNum - 1);

    // Check if eager (overridden in main.dart)
    final isEager = _isEagerProvider(id);

    return ProviderInfo(
      id: id,
      type: type,
      file: filePath,
      line: lineNum,
      isAutoDispose: isAutoDispose,
      isFamily: isFamily,
      hasKeepAlive: hasKeepAlive,
      cacheTime: cacheTime,
      staleTime: staleTime,
      dependsOn: dependsOn,
      isEager: isEager,
    );
  }

  bool _hasKeepAlive(String line, List<String> allLines, {required int i}) {
    // Check current line and next few lines for keepAlive: true
    for (int j = i; j < allLines.length && j < i + 10; j++) {
      if (allLines[j].contains('keepAlive:') && allLines[j].contains('true')) {
        return true;
      }
    }
    return false;
  }

  Duration? _extractDuration(String line, String param) {
    final match = RegExp(
      r'$param:\s*Duration\((?:milliseconds|seconds|minutes|hours):\s*(\d+)\)',
    ).firstMatch(line);
    if (match != null) {
      final value = int.parse(match.group(1)!);
      final unitMatch = RegExp(r'Duration\((\w+):').firstMatch(line);
      final unit = unitMatch?.group(1) ?? 'milliseconds';
      switch (unit) {
        case 'milliseconds':
          return Duration(milliseconds: value);
        case 'seconds':
          return Duration(seconds: value);
        case 'minutes':
          return Duration(minutes: value);
        case 'hours':
          return Duration(hours: value);
      }
    }
    return null;
  }

  List<String> _extractDependencies(List<String> allLines, int startLine) {
    final deps = <String>[];
    // Look for ref.watch/read/listen in the provider body
    int braceCount = 0;
    bool inBody = false;

    for (int i = startLine; i < allLines.length; i++) {
      final line = allLines[i];
      if (line.contains('(') || line.contains('{')) {
        braceCount += '{('.allMatches(line).length;
      }
      if (line.contains(')') || line.contains('}')) {
        braceCount -= ')}'.allMatches(line).length;
      }

      if (!inBody && (line.contains('=>') || line.contains('{'))) {
        inBody = true;
      }

      if (inBody) {
        // Find ref.watch/read/listen calls
        final matches = RegExp(r'ref\.(watch|read|listen)\((\w+)')
            .allMatches(line);
        for (final m in matches) {
          final dep = m.group(2)!;
          if (!deps.contains(dep)) deps.add(dep);
        }
      }

      if (inBody && braceCount <= 0) break;
    }

    return deps;
  }

  bool _isEagerProvider(String id) {
    // Check if overridden in main.dart
    try {
      final mainContent = File('lib/main.dart').readAsStringSync();
      return mainContent.contains('$id.overrideWith') ||
          mainContent.contains('$id.overrideWithValue');
    } catch (_) {
      return false;
    }
  }
}

/// Runtime measurement using ProviderLogger.
class RuntimeAuditor {
  static const String loggerCode = '''
// ProviderLogger for runtime audit (T-PERF-02)
class ProviderLogger extends ProviderObserver {
  @override
  void didAddProvider(ProviderBase<Object?> provider, Object? value, ProviderContainer container) {
    if (provider.name != null) {
      print('[ProviderLogger] CREATE \${provider.name}: \${provider.runtimeType}');
    }
  }

  @override
  void didDisposeProvider(ProviderBase<Object?> provider, ProviderContainer container) {
    if (provider.name != null) {
      print('[ProviderLogger] DISPOSE \${provider.name}');
    }
  }

  @override
  void providerDidFail(ProviderBase<Object?> provider, Object error, StackTrace stackTrace, ProviderContainer container) {
    if (provider.name != null) {
      print('[ProviderLogger] ERROR \${provider.name}: \$error');
    }
  }
}
''';

  static void generateLoggerFile() {
    final dir = Directory('lib/core/logging');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final file = File('${dir.path}/provider_logger.dart');
    file.writeAsStringSync('''// Generated by provider_audit.dart — T-PERF-02
// DO NOT EDIT MANUALLY

import 'package:flutter_riverpod/flutter_riverpod.dart';

$loggerCode
''');
  }
}

void main(List<String> arguments) async {
  final parser = ArgParser()
    ..addFlag('help', abbr: 'h', help: 'Show usage')
    ..addFlag('generate-logger', help: 'Generate ProviderLogger file')
    ..addFlag('markdown', help: 'Output as Markdown table')
    ..addOption('output', abbr: 'o', help: 'Output file path');

  final results = parser.parse(arguments);

  if (results['help'] as bool) {
    print(parser.usage);
    return;
  }

  if (results['generate-logger'] as bool) {
    RuntimeAuditor.generateLoggerFile();
    print('Generated lib/core/logging/provider_logger.dart');
    return;
  }

  // Scan provider files
  final providerDirs = ['lib/domain/providers', 'lib/data/providers'];

  final allProviders = <ProviderInfo>[];

  for (final dirPath in providerDirs) {
    final dir = Directory(dirPath);
    if (!dir.existsSync()) continue;

    for (final entity in dir.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        final content = entity.readAsStringSync();
        final parser = ProviderParser(content, entity.path);
        allProviders.addAll(parser.parse());
      }
    }
  }

  // Sort by classification (critical first), then by file
  allProviders.sort((a, b) {
    final aCrit = a._classify().startsWith('CRÍTICO') ? 0 : 1;
    final bCrit = b._classify().startsWith('CRÍTICO') ? 0 : 1;
    if (aCrit != bCrit) return aCrit - bCrit;
    return a.file.compareTo(b.file);
  });

  // Output
  String output;
  if (results['markdown'] as bool) {
    output = _generateMarkdown(allProviders);
  } else {
    output = _generateJson(allProviders);
  }

  final outputPath = results['output'] as String?;
  if (outputPath != null) {
    File(outputPath).writeAsStringSync(output);
    print('Audit written to $outputPath');
  } else {
    print(output);
  }
}

String _generateJson(List<ProviderInfo> providers) {
  final json = providers.map((p) => p.toJson()).toList();
  return JsonEncoder.withIndent('  ').convert(json);
}

String _generateMarkdown(List<ProviderInfo> providers) {
  final buffer = StringBuffer();
  buffer.writeln('# Riverpod Provider Audit — T-PERF-02');
  buffer.writeln('');
  buffer.writeln('Generated: ${DateTime.now().toIso8601String()}');
  buffer.writeln('Total providers: ${providers.length}');
  buffer.writeln('');

  buffer.writeln(
    '| Provider ID | Type | File | Line | AutoDispose | Family | KeepAlive | CacheTime | StaleTime | Dependencies | Eager | Classification |',
  );
  buffer.writeln(
    '|-------------|------|------|------|-------------|--------|-----------|-----------|-----------|--------------|-------|----------------|',
  );

  for (final p in providers) {
    buffer.write('| ${p.id} ');
    buffer.write('| ${p.type} ');
    buffer.write('| ${p.file} ');
    buffer.write('| ${p.line} ');
    buffer.write('| ${p.isAutoDispose ? "✓" : "✗"} ');
    buffer.write('| ${p.isFamily ? "✓" : "✗"} ');
    buffer.write('| ${p.hasKeepAlive ? "✓" : "✗"} ');
    buffer.write('| ${p.cacheTime?.inMilliseconds ?? "—"} ');
    buffer.write('| ${p.staleTime?.inMilliseconds ?? "—"} ');
    buffer.write('| ${p.dependsOn.join(", ")} ');
    buffer.write('| ${p.isEager ? "✓" : "✗"} ');
    buffer.write('| ${p._classify()} |\n');
  }

  buffer.writeln('');
  buffer.writeln('## Summary by Classification');
  buffer.writeln('');

  final critical = providers
      .where((p) => p._classify().startsWith('CRÍTICO'))
      .toList();
  final nonCritical = providers
      .where((p) => p._classify().startsWith('NO CRÍTICO'))
      .toList();

  buffer.writeln('### CRÍTICO (eager) — ${critical.length} providers');
  for (final p in critical) {
    buffer.writeln('- **${p.id}** (${p.type}) — ${p.file}:${p.line}');
  }

  buffer.writeln('');
  buffer.writeln('### NO CRÍTICO (lazy) — ${nonCritical.length} providers');
  for (final p in nonCritical) {
    buffer.writeln('- **${p.id}** (${p.type}) — ${p.file}:${p.line}');
  }

  return buffer.toString();
}
