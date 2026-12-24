import '../core/engine/codec.dart';

/// Normalized, non-destructive camera inside an optional atlas cell.
final class Appearance {
  const Appearance({
    this.art = '',
    this.columns = 1,
    this.rows = 1,
    this.index = 0,
    this.zoom = 1,
    this.x = 0,
    this.y = 0,
    this.ink = 0,
    this.vignette = .16,
    this.foil = false,
    this.color,
  });

  final String art;
  final int? color;
  final int columns, rows, index;
  final double zoom, x, y, ink, vignette;
  final bool foil;

  Appearance copyWith({
    String? art,
    int? columns,
    int? rows,
    int? index,
    double? zoom,
    double? x,
    double? y,
    double? ink,
    double? vignette,
    bool? foil,
    int? color,
  }) => Appearance(
    art: art ?? this.art,
    color: color ?? this.color,
    columns: columns ?? this.columns,
    rows: rows ?? this.rows,
    index: index ?? this.index,
    zoom: zoom ?? this.zoom,
    x: x ?? this.x,
    y: y ?? this.y,
    ink: ink ?? this.ink,
    vignette: vignette ?? this.vignette,
    foil: foil ?? this.foil,
  );

  factory Appearance.fromJson(Json j) {
    double number(String key, double fallback, double min, double max) =>
        ((j[key] as num?) ?? fallback).clamp(min, max).toDouble();
    final cols = (j['columns'] as int? ?? 1).clamp(1, 32).toInt();
    final rows = (j['rows'] as int? ?? 1).clamp(1, 32).toInt();
    return Appearance(
      art: j['art'] as String? ?? '',
      color: (j['color'] as int?)?.clamp(0, 0xffffff),
      columns: cols,
      rows: rows,
      index: (j['index'] as int? ?? 0).clamp(0, cols * rows - 1).toInt(),
      zoom: number('zoom', 1, 1, 4),
      x: number('x', 0, -1, 1),
      y: number('y', 0, -1, 1),
      ink: number('ink', 0, 0, 1),
      vignette: number('vignette', .16, 0, 1),
      foil: j['foil'] as bool? ?? false,
    );
  }

  Json toJson() => {
    'art': art,
    'color': ?color,
    'columns': columns,
    'rows': rows,
    'index': index,
    'zoom': zoom,
    'x': x,
    'y': y,
    'ink': ink,
    'vignette': vignette,
    'foil': foil,
  };
}
