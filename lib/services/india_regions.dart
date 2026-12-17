import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'catalogue_destinations.g.dart';

const regionAttribution =
    'State boundaries: DataMeet India community via geoBoundaries.org (CC BY 2.5 India).';

class IndiaRegionIndex {
  IndiaRegionIndex._(this._areas);

  static Future<IndiaRegionIndex>? _loading;

  static Future<IndiaRegionIndex> load() => _loading ??= rootBundle
      .loadString('assets/geography/india-adm1.json')
      .then(IndiaRegionIndex.decode);

  // The asset contains a compact copy of the pinned, licensed ADM1 snapshot.
  // DataMeet's coordinates are rounded to 5 decimal places before encoding.
  factory IndiaRegionIndex.decode(String encoded) {
    final data = jsonDecode(encoded) as Map<String, dynamic>;
    final areas = <String, List<List<_Ring>>>{};
    for (final entry in data.entries) {
      areas[entry.key] = [
        for (final polygon in entry.value as List)
          [for (final ring in polygon as List) _Ring.decode(ring as String)],
      ];
    }
    if (areas.isEmpty || areas.values.any((list) => list.isEmpty)) {
      throw const FormatException('No state boundaries.');
    }
    return IndiaRegionIndex._(areas);
  }

  final Map<String, List<List<_Ring>>> _areas;

  List<String> get regions => _areas.keys.toList(growable: false);

  String? canonical(Object? name) {
    if (name is! String) return null;
    final normalized = _words(name).join(' ');
    for (final known in _areas.keys) {
      if (_words(known).join(' ') == normalized) return known;
    }
    return null;
  }

  String? atPin(Object? lat, Object? lon) {
    if (lat is! num ||
        lon is! num ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat < 5 ||
        lat > 39 ||
        lon < 65 ||
        lon > 100) {
      return null;
    }
    final latScale = math.cos(lat * math.pi / 180);
    String? match;
    for (final entry in _areas.entries) {
      for (final polygon in entry.value) {
        final outer = polygon.first;
        if (!outer.inBounds(lon, lat) || !outer.contains(lon, lat)) continue;
        if (polygon.skip(1).any((hole) => hole.contains(lon, lat))) continue;
        // Conservatively refuse pins near a state/coast line. The public
        // source is suitable for filtering, not for surveying or an address.
        if (polygon.any((ring) => ring.nearEdge(lon, lat, latScale))) {
          return null;
        }
        if (match != null && match != entry.key) return null;
        match = entry.key;
      }
    }
    return match;
  }

  String? tripRegion(Map<String, dynamic> trip) {
    // A stored field is authoritative for new explicit/manual or generated trips.
    if (trip['region'] != null) return canonical(trip['region']);

    // Before a region field existed, generated trips stored a stable title
    // and planner metadata. Never use an arbitrary manually entered title
    // (or an added marketplace stop) to recover a trip's state.
    final title = trip['title'];
    final looksGenerated =
        trip['source'] == 'planner' ||
        (trip['budgetTier'] is String &&
            trip['durationDays'] is int &&
            trip['totalCost'] is num);
    if (!looksGenerated ||
        title is! String ||
        !title.toLowerCase().startsWith('trip to ')) {
      return null;
    }
    final query = _words(title.substring(8)).toSet();
    if (query.isEmpty) return null;
    final matches = {
      for (final (place, region) in catalogueDestinations)
        if (_words('$place $region').toSet().containsAll(query)) region,
    };
    return matches.length == 1 ? canonical(matches.single) : null;
  }

  bool permitsStop(Map<String, dynamic> trip, Map<String, dynamic> listing) {
    final tripState = tripRegion(trip);
    return tripState != null &&
        tripState == atPin(listing['latitude'], listing['longitude']);
  }
}

Iterable<String> _words(String text) => RegExp('[a-z0-9]+')
    .allMatches(text.toLowerCase().replaceAll('&', ' and '))
    .map((match) => match.group(0)!)
    .where((word) => word != 'india');

class _Ring {
  _Ring(this._x, this._y)
    : minX = _x.reduce(math.min),
      maxX = _x.reduce(math.max),
      minY = _y.reduce(math.min),
      maxY = _y.reduce(math.max);

  factory _Ring.decode(String encoded) {
    final bytes = base64.decode(encoded);
    var offset = 0;
    int varint() {
      var result = 0, shift = 0;
      while (offset < bytes.length && shift < 35) {
        final byte = bytes[offset++];
        result |= (byte & 127) << shift;
        if (byte < 128) return result.isEven ? result ~/ 2 : -(result ~/ 2) - 1;
        shift += 7;
      }
      throw const FormatException('Invalid state-boundary coordinate.');
    }

    var x = 0, y = 0;
    final xs = <double>[], ys = <double>[];
    while (offset < bytes.length) {
      x += varint();
      y += varint();
      xs.add(x / 100000);
      ys.add(y / 100000);
    }
    if (xs.length < 3) throw const FormatException('Incomplete boundary ring.');
    return _Ring(xs, ys);
  }

  final List<double> _x, _y;
  final double minX, maxX, minY, maxY;

  bool inBounds(num x, num y) =>
      x >= minX && x <= maxX && y >= minY && y <= maxY;

  bool contains(num x, num y) {
    if (!inBounds(x, y)) return false;
    var inside = false;
    for (var i = 0, j = _x.length - 1; i < _x.length; j = i++) {
      if ((_y[i] > y) != (_y[j] > y) &&
          x < _x[i] + (_x[j] - _x[i]) * (y - _y[i]) / (_y[j] - _y[i])) {
        inside = !inside;
      }
    }
    return inside;
  }

  bool nearEdge(num x, num y, double latScale) {
    const margin = 0.0045; // Roughly 500 m; decline ambiguous inputs.
    for (var i = 0, j = _x.length - 1; i < _x.length; j = i++) {
      final ax = (_x[i] - x) * latScale, ay = _y[i] - y;
      final bx = (_x[j] - x) * latScale, by = _y[j] - y;
      if (math.min(ax, bx) > margin ||
          math.max(ax, bx) < -margin ||
          math.min(ay, by) > margin ||
          math.max(ay, by) < -margin) {
        continue;
      }
      final dx = bx - ax, dy = by - ay;
      final lengthSquared = dx * dx + dy * dy;
      final along = lengthSquared == 0
          ? 0.0
          : (-(ax * dx + ay * dy) / lengthSquared).clamp(0.0, 1.0);
      final px = ax + along * dx, py = ay + along * dy;
      if (px * px + py * py <= margin * margin) return true;
    }
    return false;
  }
}
