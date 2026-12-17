import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

TileLayer openStreetMapTiles({VoidCallback? onError}) => TileLayer(
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: 'com.example.smart_tourism',
  errorTileCallback: onError == null ? null : (_, _, _) => onError(),
);

class OpenStreetMapCredit extends StatelessWidget {
  const OpenStreetMapCredit({super.key});

  @override
  Widget build(BuildContext context) => SimpleAttributionWidget(
    source: const Text('© OpenStreetMap contributors'),
    onTap: () async {
      await Clipboard.setData(
        const ClipboardData(text: 'https://www.openstreetmap.org/copyright'),
      );
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('OpenStreetMap attribution link copied.'),
          ),
        );
      }
    },
  );
}

class BaseMapWidget extends StatelessWidget {
  final LatLng center;
  final List<Marker> markers;
  final ValueChanged<LatLng>? onTap;

  const BaseMapWidget({
    super.key,
    required this.center,
    required this.markers,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => FlutterMap(
    options: MapOptions(
      initialCenter: center,
      initialZoom: 13,
      onTap: onTap == null ? null : (_, point) => onTap!(point),
    ),
    children: [
      openStreetMapTiles(),
      MarkerLayer(markers: markers),
      const OpenStreetMapCredit(),
    ],
  );
}
