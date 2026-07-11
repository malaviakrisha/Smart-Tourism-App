import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smart_tourism/models/itinerary_item.dart';
import 'package:smart_tourism/services/itinerary_cache_service.dart';
import 'package:smart_tourism/screens/maps/itinerary_map_page.dart';

// Riverpod state providers for the travel query inputs
final destinationProvider = StateProvider<String>((ref) => "Uttarakhand");
final budgetTierProvider = StateProvider<String>((ref) => "budget");
final durationDaysProvider = StateProvider<int>((ref) => 3);
final isLoadingProvider = StateProvider<bool>((ref) => false);
final itineraryResultProvider = StateProvider<Itinerary?>((ref) => null);

class ChatbotPage extends ConsumerWidget {
  const ChatbotPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final destination = ref.watch(destinationProvider);
    final budgetTier = ref.watch(budgetTierProvider);
    final durationDays = ref.watch(durationDaysProvider);
    final isLoading = ref.watch(isLoadingProvider);
    final itinerary = ref.watch(itineraryResultProvider);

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
        child: Column(
          children: [
            // Input Controls Card
            _buildInputCard(context, ref, destination, budgetTier, durationDays, isLoading),
            
            // Results view
            Expanded(
              child: isLoading
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(color: Colors.deepPurple),
                          SizedBox(height: 16),
                          Text(
                            "Running LangGraph agent pipeline...",
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                          ),
                          SizedBox(height: 4),
                          Text(
                            "Querying Qdrant Cloud & verifying in Firestore",
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  : itinerary == null
                      ? _buildWelcomeState()
                      : _buildItineraryResult(context, itinerary, ref),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputCard(
    BuildContext context,
    WidgetRef ref,
    String destination,
    String budgetTier,
    int durationDays,
    bool isLoading,
  ) {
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
                hintText: "Enter destination (e.g. Rishikesh, Dehradun)",
                prefixIcon: const Icon(Icons.location_on, color: Colors.indigo),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              ),
              onChanged: (val) => ref.read(destinationProvider.notifier).state = val,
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
                        value: budgetTier,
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
                          if (val != null) ref.read(budgetTierProvider.notifier).state = val;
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
                        value: durationDays,
                        decoration: InputDecoration(
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                        ),
                        items: List.generate(14, (index) => index + 1)
                            .map((day) => DropdownMenuItem(value: day, child: Text("$day Days")))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) ref.read(durationDaysProvider.notifier).state = val;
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
                onPressed: isLoading
                    ? null
                    : () async {
                        ref.read(isLoadingProvider.notifier).state = true;
                        try {
                          final result = await ItineraryCacheService.instance.getItinerary(
                            destination: destination.isEmpty ? "Uttarakhand" : destination,
                            budgetTier: budgetTier,
                            durationDays: durationDays,
                          );
                          ref.read(itineraryResultProvider.notifier).state = result;
                        } catch (e) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("Failed to compile itinerary: $e")),
                          );
                        } finally {
                          ref.read(isLoadingProvider.notifier).state = false;
                        }
                      },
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
          Icon(Icons.map_outlined, size: 72, color: Colors.indigo.withOpacity(0.3)),
          const SizedBox(height: 16),
          const Text(
            "Ready to Plan Your Journey?",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
          ),
          const SizedBox(height: 8),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              "Enter a city in Uttarakhand to trigger the AI multi-agent RAG engine and view plotted routes.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItineraryResult(BuildContext context, Itinerary itinerary, WidgetRef ref) {
    final isOffline = itinerary.validationErrors.any((e) => e.contains("Unable to contact server"));

    return ListView(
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
                      "Running in Offline Mode. Cached route rendered.",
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
                    Text(
                      "Trip to ${itinerary.destination}",
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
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
                if (itinerary.checkpoints.isNotEmpty)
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