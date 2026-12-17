import 'dart:math' as math;
import 'dart:ui';

import 'package:muscle_mapper/muscle_mapper.dart';

/// Pre-parsed muscle geometry for a single anatomy view.
class MusclePathSet {
  const MusclePathSet({required this.paths, required this.viewBox});

  final Map<Muscle, Path> paths;
  final Rect viewBox;

  bool get isEmpty => paths.isEmpty;
}

/// Parses the muscle layers of the packaged anatomy SVGs once per view and
/// caches the resulting [Path]s. Repaints draw the cached paths, so a repaint
/// never allocates a new [Path].
class MusclePathCache {
  MusclePathCache({
    this.gender = AnatomyGender.male,
    AnatomyStyle style = AnatomyStyle.minimal,
    AnatomyAssetProvider? provider,
  }) : style = style,
       _provider = provider ?? DefaultAnatomyProvider(style: style);

  final AnatomyGender gender;
  final AnatomyStyle style;
  final AnatomyAssetProvider _provider;

  final Map<AnatomyView, Future<MusclePathSet>> _cache = {};

  Future<MusclePathSet> forView(AnatomyView view) {
    return _cache.putIfAbsent(view, () => _load(view));
  }

  void clear() => _cache.clear();

  Future<MusclePathSet> _load(AnatomyView view) async {
    final raw = await _provider.getAnatomySvgRawString(gender, view);
    final viewBox = _parseViewBox(raw);
    final paths = <Muscle, Path>{};
    for (final muscle in Muscle.values) {
      final path = Path();
      for (final id in muscle.svgIds) {
        for (final data in _pathDataForGroup(raw, id)) {
          path.addPath(parseSvgPathData(data), Offset.zero);
        }
      }
      if (!path.getBounds().isEmpty) paths[muscle] = path;
    }
    return MusclePathSet(paths: Map.unmodifiable(paths), viewBox: viewBox);
  }

  Rect _parseViewBox(String svg) {
    final match = RegExp(r'viewBox="([^"]+)"').firstMatch(svg);
    if (match == null) return const Rect.fromLTWH(0, 0, 1, 1);
    final parts = match
        .group(1)!
        .trim()
        .split(RegExp(r'[\s,]+'))
        .map(double.parse)
        .toList();
    if (parts.length != 4) return const Rect.fromLTWH(0, 0, 1, 1);
    return Rect.fromLTWH(parts[0], parts[1], parts[2], parts[3]);
  }

  Iterable<String> _pathDataForGroup(String svg, String id) sync* {
    final group = RegExp(
      '<g[^>]*\\bid="${RegExp.escape(id)}"[^>]*>([\\s\\S]*?)</g>',
    ).firstMatch(svg);
    if (group == null) return;
    for (final match in RegExp(r'\bd="([^"]*)"').allMatches(group.group(1)!)) {
      final data = match.group(1)!.trim();
      if (data.isNotEmpty && data != id) yield data;
    }
  }
}

/// Converts SVG path data into a Flutter [Path].
///
/// Supports the absolute and relative commands used by the bundled anatomy
/// assets: M/L/H/V/C/S/Q/T/Z. Arc commands are not emitted by these assets;
/// any unsupported command throws a [FormatException] instead of looping.
Path parseSvgPathData(String data) {
  final tokens = _tokenize(data);
  final path = Path();
  var index = 0;
  var command = '';
  var currentX = 0.0;
  var currentY = 0.0;
  var startX = 0.0;
  var startY = 0.0;
  double? cubicControlX;
  double? cubicControlY;
  double? quadControlX;
  double? quadControlY;

  bool has() => index < tokens.length;
  double read() => tokens[index++] as double;

  bool isCubic(String c) => c == 'C' || c == 'c' || c == 'S' || c == 's';
  bool isQuad(String c) => c == 'Q' || c == 'q' || c == 'T' || c == 't';

  while (has()) {
    if (tokens[index] is String) {
      command = tokens[index++] as String;
    } else if (command == 'M') {
      command = 'L';
    } else if (command == 'm') {
      command = 'l';
    } else if (command.isEmpty || command == 'Z' || command == 'z') {
      // A number with no drawing command would loop forever below.
      throw FormatException(
        'SVG path data has a number without a command: "$data"',
      );
    }

    if (!isCubic(command)) {
      cubicControlX = null;
      cubicControlY = null;
    }
    if (!isQuad(command)) {
      quadControlX = null;
      quadControlY = null;
    }

    switch (command) {
      case 'M':
        currentX = read();
        currentY = read();
        path.moveTo(currentX, currentY);
        startX = currentX;
        startY = currentY;
      case 'm':
        currentX += read();
        currentY += read();
        path.moveTo(currentX, currentY);
        startX = currentX;
        startY = currentY;
      case 'L':
        currentX = read();
        currentY = read();
        path.lineTo(currentX, currentY);
      case 'l':
        currentX += read();
        currentY += read();
        path.lineTo(currentX, currentY);
      case 'H':
        currentX = read();
        path.lineTo(currentX, currentY);
      case 'h':
        currentX += read();
        path.lineTo(currentX, currentY);
      case 'V':
        currentY = read();
        path.lineTo(currentX, currentY);
      case 'v':
        currentY += read();
        path.lineTo(currentX, currentY);
      case 'C':
        final x1 = read();
        final y1 = read();
        final x2 = read();
        final y2 = read();
        currentX = read();
        currentY = read();
        path.cubicTo(x1, y1, x2, y2, currentX, currentY);
        cubicControlX = x2;
        cubicControlY = y2;
      case 'c':
        final x1 = currentX + read();
        final y1 = currentY + read();
        final x2 = currentX + read();
        final y2 = currentY + read();
        currentX += read();
        currentY += read();
        path.cubicTo(x1, y1, x2, y2, currentX, currentY);
        cubicControlX = x2;
        cubicControlY = y2;
      case 'S':
        final x1 = cubicControlX == null
            ? currentX
            : 2 * currentX - cubicControlX;
        final y1 = cubicControlY == null
            ? currentY
            : 2 * currentY - cubicControlY;
        final x2 = read();
        final y2 = read();
        currentX = read();
        currentY = read();
        path.cubicTo(x1, y1, x2, y2, currentX, currentY);
        cubicControlX = x2;
        cubicControlY = y2;
      case 's':
        final x1 = cubicControlX == null
            ? currentX
            : 2 * currentX - cubicControlX;
        final y1 = cubicControlY == null
            ? currentY
            : 2 * currentY - cubicControlY;
        final x2 = currentX + read();
        final y2 = currentY + read();
        currentX += read();
        currentY += read();
        path.cubicTo(x1, y1, x2, y2, currentX, currentY);
        cubicControlX = x2;
        cubicControlY = y2;
      case 'Q':
        final x1 = read();
        final y1 = read();
        currentX = read();
        currentY = read();
        path.quadraticBezierTo(x1, y1, currentX, currentY);
        quadControlX = x1;
        quadControlY = y1;
      case 'q':
        final x1 = currentX + read();
        final y1 = currentY + read();
        currentX += read();
        currentY += read();
        path.quadraticBezierTo(x1, y1, currentX, currentY);
        quadControlX = x1;
        quadControlY = y1;
      case 'T':
        final x1 = quadControlX == null
            ? currentX
            : 2 * currentX - quadControlX;
        final y1 = quadControlY == null
            ? currentY
            : 2 * currentY - quadControlY;
        currentX = read();
        currentY = read();
        path.quadraticBezierTo(x1, y1, currentX, currentY);
        quadControlX = x1;
        quadControlY = y1;
      case 't':
        final x1 = quadControlX == null
            ? currentX
            : 2 * currentX - quadControlX;
        final y1 = quadControlY == null
            ? currentY
            : 2 * currentY - quadControlY;
        currentX += read();
        currentY += read();
        path.quadraticBezierTo(x1, y1, currentX, currentY);
        quadControlX = x1;
        quadControlY = y1;
      case 'Z':
      case 'z':
        path.close();
        currentX = startX;
        currentY = startY;
      default:
        // Consuming nothing here would spin on unsupported commands (e.g. A/a).
        throw FormatException('Unsupported SVG path command "$command"');
    }
  }

  return path;
}

final RegExp _numberPattern = RegExp(
  r'[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?',
);
final RegExp _commandPattern = RegExp(r'[A-Za-z]');

List<Object> _tokenize(String data) {
  final tokens = <Object>[];
  var index = 0;
  while (index < data.length) {
    final char = data[index];
    if (_commandPattern.hasMatch(char)) {
      tokens.add(char);
      index++;
      continue;
    }
    final match = _numberPattern.matchAsPrefix(data, index);
    if (match != null) {
      tokens.add(double.parse(match.group(0)!));
      index = match.end;
      continue;
    }
    index++;
  }
  return tokens;
}

/// Scales [viewBox] into [size] with [BoxFit.contain] semantics, matching the
/// SVG renderer used underneath the overlay.
double containScale(Size size, Rect viewBox) {
  return math.min(size.width / viewBox.width, size.height / viewBox.height);
}

Offset containOffset(Size size, Rect viewBox) {
  final scale = containScale(size, viewBox);
  return Offset(
    (size.width - viewBox.width * scale) / 2 - viewBox.left * scale,
    (size.height - viewBox.height * scale) / 2 - viewBox.top * scale,
  );
}
