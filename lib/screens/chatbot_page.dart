import 'package:flutter/material.dart';
import 'package:smart_tourism/services/trip_query.dart';
import 'package:smart_tourism/models/itinerary_item.dart';
import 'package:smart_tourism/services/itinerary_cache_service.dart';
import 'package:smart_tourism/screens/maps/itinerary_map_page.dart';

class ChatbotPage extends StatefulWidget {
  const ChatbotPage({super.key, this.lookup});

  final TripLookup? lookup;

  @override
  State<ChatbotPage> createState() => _ChatbotPageState();
}

class _ChatbotPageState extends State<ChatbotPage> {
  // Scope form fields and results to this screen. Returning to a new planner
  // must not restore a previous destination behind an empty text field.
  String destination = '';
  String budgetTier = 'budget';
  int durationDays = 3;
  bool isLoading = false;
  int _revision = 0;
  String? _inputError;
  String? _requestError;
  TripResult? _result;

  void _change(VoidCallback update) {
    setState(() {
      update();
      _revision++;
      isLoading = false;
      _result = null;
      _inputError = null;
      _requestError = null;
    });
  }

  Future<void> _generate() async {
    if (isLoading) return;
    if (destination.trim().isEmpty || destination.trim().length > 100) {
      setState(() => _inputError = destination.trim().isEmpty
          ? 'Enter a destination.'
          : 'Use 100 characters or fewer.');
      return;
    }
    FocusScope.of(context).unfocus();
    final query = TripQuery(
      destination: destination, budgetTier: budgetTier, durationDays: durationDays,
    );
    final revision = ++_revision;
    bool current() => mounted && revision == _revision;
    setState(() {
      isLoading = true;
      _result = null;
      _requestError = null;
    });
    try {
      final lookup = widget.lookup ?? ItineraryCacheService.instance.getItinerary;
      final result = await lookup(query, current);
      if (current()) setState(() => _result = result);
    } catch (error) {
      if (current()) {
        setState(() => _requestError = error is TripFailure
            ? error.message : 'Could not load this trip. Please try again.');
      }
    } finally {
      if (current()) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.deepPurple, Colors.indigo],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        title: const Text(
          'AI Travel Assistant (RAG)',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: Container(
        color: Colors.grey.shade50,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            // Input Controls Card
            _buildInputCard(),
            
            // Results view
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: isLoading
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(color: Colors.deepPurple),
                          SizedBox(height: 16),
                          Text(
                            "Planning your trip…",
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                          ),
                          SizedBox(height: 4),
                          Text(
                            "Finding matching places",
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  : _requestError != null
                      ? Center(child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(_requestError!, textAlign: TextAlign.center)))
                      : result == null
                          ? _buildWelcomeState()
                          : _buildItineraryResult(context, result.trip, result.fromCache),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputCard() {
    return Card(
      margin: const EdgeInsets.all(12),
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Where do you want to explore?",
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.indigo),
            ),
            const SizedBox(height: 8),
            
            // Destination input
            TextField(
              decoration: InputDecoration(
                hintText: "Try Kerala or Rishikesh",
                errorText: _inputError,
                prefixIcon: const Icon(Icons.location_on, color: Colors.indigo),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              ),
              onChanged: (val) => _change(() => destination = val),
            ),
            const SizedBox(height: 12),
            
            Row(
              children: [
                // Budget Selection
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Budget Tier",
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      DropdownButtonFormField<String>(
                        initialValue: budgetTier,
                        isExpanded: true,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                        ),
                        items: const [
                          DropdownMenuItem(value: "budget", child: Text("Budget")),
                          DropdownMenuItem(value: "moderate", child: Text("Moderate")),
                          DropdownMenuItem(value: "luxury", child: Text("Luxury")),
                        ],
                        onChanged: (val) {
                          if (val != null) _change(() => budgetTier = val);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                
                // Duration Selection
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Duration (Days)",
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      DropdownButtonFormField<int>(
                        initialValue: durationDays,
                        isExpanded: true,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                        ),
                        items: List.generate(14, (index) => index + 1)
                            .map((day) => DropdownMenuItem(value: day, child: Text("$day Days")))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) _change(() => durationDays = val);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            // Action Button
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: isLoading ? null : _generate,
                icon: const Icon(Icons.auto_awesome),
                label: const Text(
                  "Generate Route Itinerary",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWelcomeState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.map_outlined, size: 72, color: Colors.indigo.withValues(alpha: 0.3)),
          const SizedBox(height: 16),
          const Text(
            "Ready to Plan Your Journey?",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
          ),
          const SizedBox(height: 8),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              "Enter a city or region, then choose a budget and trip length.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItineraryResult(BuildContext context, Itinerary itinerary, bool isOffline) {

    return ListView(
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        // Offline Status Warning Banner
        if (isOffline)
          Card(
            color: Colors.amber.shade50,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.offline_bolt, color: Colors.amber.shade800),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Saved copy from the last 24 hours. Reconnect for updates.",
                      style: TextStyle(color: Colors.amber.shade900, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // General Itinerary Meta Info Card
        Card(
          color: Colors.indigo.shade900,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        "Trip to ${itinerary.destination}",
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        itinerary.budgetTier.toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  "Duration: ${itinerary.durationDays} Days  •  Estimated Total: ₹${itinerary.totalCost}",
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 12),
                
                // Link Button to Google Maps Plotted Route
                if (itinerary.isValid && itinerary.checkpoints.isNotEmpty)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ItineraryMapPage(itineraryId: itinerary.id),
                          ),
                        );
                      },
                      icon: const Icon(Icons.map, color: Colors.indigo),
                      label: const Text(
                        "Plot Route on OpenStreetMap",
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        
        // Agent validation errors warning card
        if (itinerary.validationErrors.isNotEmpty && !isOffline)
          Card(
            color: Colors.red.shade50,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning, color: Colors.red.shade800),
                      const SizedBox(width: 8),
                      Text(
                        "Validator Alerts (${itinerary.validationErrors.length})",
                        style: TextStyle(color: Colors.red.shade900, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...itinerary.validationErrors.map((err) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          "• $err",
                          style: TextStyle(color: Colors.red.shade700, fontSize: 13),
                        ),
                      )),
                ],
              ),
            ),
          ),
          
        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.only(left: 8, bottom: 8),
          child: Text(
            "PLANNED ROUTE SEQUENCE",
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey),
          ),
        ),

        // Render checkpoints list
        if (itinerary.checkpoints.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text("No checkpoints available for this itinerary."),
            ),
          )
        else
          ...List.generate(itinerary.checkpoints.length, (index) {
            final cp = itinerary.checkpoints[index];
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Timeline Line and Dot
                Column(
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      margin: const EdgeInsets.only(top: 14),
                      decoration: const BoxDecoration(
                        color: Colors.deepPurple,
                        shape: BoxShape.circle,
                      ),
                    ),
                    if (index < itinerary.checkpoints.length - 1)
                      Container(
                        width: 2,
                        height: 70,
                        color: Colors.deepPurple.shade200,
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                
                // Checkpoint Card details
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.grey.shade200,
                          offset: const Offset(0, 2),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cp.name,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black87),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "⏰ ${cp.recommendedHour.toUpperCase()}",
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                            ),
                            Text(
                              "Estimated: ₹${cp.cost.toInt()}",
                              style: const TextStyle(fontSize: 13, color: Colors.indigo, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }),
        const SizedBox(height: 24),
      ],
    );
  }
}