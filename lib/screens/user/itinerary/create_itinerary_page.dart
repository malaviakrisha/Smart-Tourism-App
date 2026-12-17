import 'package:flutter/material.dart';

import '../../../services/itinerary_cache_service.dart';
import '../../../services/india_regions.dart';

class CreateItineraryPage extends StatefulWidget {
  const CreateItineraryPage({super.key, this.save, this.regions});
  final Future<void> Function(String, String)? save;
  final Future<IndiaRegionIndex> Function()? regions;

  @override
  State<CreateItineraryPage> createState() => _CreateItineraryPageState();
}

class _CreateItineraryPageState extends State<CreateItineraryPage> {
  final _title = TextEditingController();
  late final _regions = (widget.regions ?? IndiaRegionIndex.load)();
  String? _region;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_saving) return;
    final text = _title.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Enter a trip name.');
      return;
    }
    final region = _region;
    if (region == null) {
      setState(
        () => _error = 'Choose the state or union territory for this trip.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.save != null) {
        await widget.save!(text, region);
      } else {
        await ItineraryCacheService.instance.queueOfflineItineraryCreation(
          text,
          region: region,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save this trip. Check your account and retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New trip')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _title,
            enabled: !_saving,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Trip name',
              hintText: 'Weekend in Kochi',
            ),
          ),
          FutureBuilder<IndiaRegionIndex>(
            future: _regions,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Could not load trip states.');
              }
              final index = snapshot.data;
              if (index == null) return const LinearProgressIndicator();
              return DropdownButtonFormField<String>(
                initialValue: _region,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Trip state or union territory',
                ),
                items: [
                  for (final state in index.regions)
                    DropdownMenuItem(
                      value: state,
                      child: Text(state, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                        _region = value;
                        _error = null;
                      }),
              );
            },
          ),
          const SizedBox(height: 12),
          const Text(
            'Saved on this device first. It will sync with your account when you reconnect.',
          ),
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _create,
            child: Text(_saving ? 'Saving…' : 'Save trip'),
          ),
        ],
      ),
    ),
  );
}
