import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ItineraryMapPage extends StatefulWidget {
  final String itineraryId;

  const ItineraryMapPage({
    super.key,
    required this.itineraryId,
  });

  @override
  State<ItineraryMapPage> createState() => _ItineraryMapPageState();
}

class _ItineraryMapPageState extends State<ItineraryMapPage> {
  final MapController _mapController = MapController();
  bool _didFitBounds = false;

  void _fitBounds(List<LatLng> points) {
    if (points.isEmpty || _didFitBounds) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(60.0),
        ),
      );
      setState(() {
        _didFitBounds = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Itinerary Route Map"),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('itinerary_items')
            .where('itineraryId', isEqualTo: widget.itineraryId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text(
                "No location checkpoints added to this itinerary yet.",
                style: TextStyle(fontSize: 16),
              ),
            );
          }

          final docs = snapshot.data!.docs;
          
          // Sort items by day and slot/time
          docs.sort((a, b) {
            final int dayA = a['day'] ?? 1;
            final int dayB = b['day'] ?? 1;
            if (dayA != dayB) return dayA.compareTo(dayB);
            final String slotA = a['timeSlot'] ?? '';
            final String slotB = b['timeSlot'] ?? '';
            return slotA.compareTo(slotB);
          });

          final List<LatLng> routePoints = [];
          final List<Marker> mapMarkers = [];

          for (int i = 0; i < docs.length; i++) {
            final doc = docs[i];
            final double lat = (doc['latitude'] as num).toDouble();
            final double lon = (doc['longitude'] as num).toDouble();
            final LatLng position = LatLng(lat, lon);
            
            routePoints.add(position);
            
            final String name = doc['shopName'] ?? 'Checkpoint';
            final String details = "Day ${doc['day']} • ${doc['timeSlot']} • ₹${doc['price']}";

            mapMarkers.add(
              Marker(
                point: position,
                width: 40,
                height: 40,
                child: Tooltip(
                  message: "$name\n$details",
                  triggerMode: TooltipTriggerMode.tap,
                  child: Icon(
                    Icons.location_pin,
                    color: i == 0 
                        ? Colors.green 
                        : (i == docs.length - 1 ? Colors.red : Colors.blueAccent),
                    size: 36,
                  ),
                ),
              ),
            );
          }

          // Trigger fitCamera once points load
          if (routePoints.isNotEmpty) {
            _fitBounds(routePoints);
          }

          final startCenter = routePoints.isNotEmpty ? routePoints.first : const LatLng(20.5937, 78.9629);

          return FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: startCenter,
              initialZoom: 12.0,
            ),
            children: [
              TileLayer(
                urlTemplate: "https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",
                subdomains: const ['a', 'b', 'c'],
              ),
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: routePoints,
                    color: Colors.blue.shade700,
                    strokeWidth: 4.0,
                  ),
                ],
              ),
              MarkerLayer(markers: mapMarkers),
            ],
          );
        },
      ),
    );
  }
}
