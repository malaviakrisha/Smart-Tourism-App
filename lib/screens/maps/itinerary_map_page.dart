import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:smart_tourism/models/itinerary_item.dart';
import 'package:smart_tourism/models/trip_stop.dart';
import 'package:smart_tourism/screens/maps/base_map_widget.dart';

class ItineraryMapPage extends StatelessWidget {
  const ItineraryMapPage({super.key, required String itineraryId})
    : _itineraryId = itineraryId,
      _stops = null,
      _tiles = null;

  ItineraryMapPage.generated({
    super.key,
    required Itinerary itinerary,
    Widget Function(BuildContext, VoidCallback)? tiles,
  }) : _itineraryId = null,
       _stops = itinerary.checkpoints.map(TripStop.checkpoint).toList(),
       _tiles = tiles;

  final String? _itineraryId;
  final List<TripStop>? _stops;
  final Widget Function(BuildContext, VoidCallback)? _tiles;

  @override
  Widget build(BuildContext context) {
    final stops = _stops;
    return Scaffold(
      appBar: AppBar(title: const Text('Trip map')),
      body: stops != null
          ? RouteMapContent(stops: stops, tiles: _tiles)
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('itinerary_items')
                  .where('itineraryId', isEqualTo: _itineraryId!)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('The saved trip could not be loaded.'),
                  );
                }
                final data = snapshot.data;
                if (data == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                return RouteMapContent(
                  stops: [
                    for (final doc in data.docs)
                      TripStop.saved(doc.id, doc.data()),
                  ],
                );
              },
            ),
    );
  }
}

class RouteMapContent extends StatefulWidget {
  const RouteMapContent({super.key, required this.stops, this.tiles});
  final List<TripStop> stops;
  final Widget Function(BuildContext, VoidCallback)? tiles;

  @override
  State<RouteMapContent> createState() => _RouteMapContentState();
}

class _RouteMapContentState extends State<RouteMapContent> {
  bool _tilesFailed = false;

  void _tileError() {
    if (_tilesFailed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_tilesFailed) setState(() => _tilesFailed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final stops = TripStop.inOrder(widget.stops);
    final byPosition = <(double, double), List<TripStop>>{};
    for (final stop in stops.where((stop) => stop.hasCoordinates)) {
      (byPosition[(stop.latitude!, stop.longitude!)] ??= []).add(stop);
    }
    LatLng point(TripStop stop) => LatLng(stop.latitude!, stop.longitude!);
    final distinct = byPosition.keys
        .map((coords) => LatLng(coords.$1, coords.$2))
        .toList();
    final route = stops
        .where((stop) => stop.hasCoordinates)
        .map(point)
        .toList();
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
      children: [
        if (distinct.isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 300,
              child: FlutterMap(
                key: ValueKey(
                  distinct.map((p) => '${p.latitude}/${p.longitude}').join('|'),
                ),
                options: MapOptions(
                  initialCenter: distinct.first,
                  initialZoom: 12,
                  initialCameraFit: distinct.length > 1
                      ? CameraFit.bounds(
                          bounds: LatLngBounds.fromPoints(distinct),
                          padding: const EdgeInsets.all(32),
                          maxZoom: 15,
                        )
                      : null,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                ),
                children: [
                  widget.tiles?.call(context, _tileError) ??
                      openStreetMapTiles(onError: _tileError),
                  if (distinct.length > 1)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: route,
                          color: scheme.primary,
                          strokeWidth: 3,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      for (final entry in byPosition.entries)
                        Marker(
                          width: 42,
                          height: 42,
                          point: LatLng(entry.key.$1, entry.key.$2),
                          child: Tooltip(
                            message: entry.value
                                .map((item) => item.name)
                                .join('\n'),
                            triggerMode: TooltipTriggerMode.tap,
                            child: Icon(
                              entry.value.length > 1
                                  ? Icons.location_on
                                  : Icons.place,
                              color: scheme.primary,
                              size: 34,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const OpenStreetMapCredit(),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text('Lines show stop order, not driving directions.'),
          ),
          if (_tilesFailed)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'The map tiles could not load. Your stops are still listed below.',
                ),
              ),
            ),
        ] else
          const Card(
            child: Padding(
              padding: EdgeInsets.all(15),
              child: Text('No stops with a map location yet.'),
            ),
          ),
        for (final stop in stops)
          ListTile(
            leading: const Icon(Icons.place_outlined),
            title: Text(stop.name),
            subtitle: Text(
              [
                if (stop.day != null) 'Day ${stop.day}',
                stop.timeLabel,
                if (!stop.hasCoordinates) 'No map location',
              ].join(' · '),
            ),
          ),
      ],
    );
  }
}
