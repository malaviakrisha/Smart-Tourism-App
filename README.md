# Smart Tourism: Zero-Cost Agentic Travel Assistant (RAG)

Welcome to **Smart Tourism**, a secure, tiered, and highly decoupled microservices-based mobile travel assistant. The application is designed to operate on extremely constrained developer hardware (e.g. dual-core i3, 20 GB disk space) with a strict zero-cost (₹0) operational budget. It offloads all heavy vector storage, index compilation, and LLM reasoning to permanent cloud free tiers (Qdrant Cloud, Upstash Redis, Groq LPU, Google Gemini).

The interactive AI voice agent and Twilio telephony pipeline are intentionally deferred to a future **Phase 2**, allowing this repository to serve as a complete, demonstratable, production-ready travel assistant portfolio project today.

---

## 🏛️ System Architecture

Traditional architectures rely on direct mobile-client-to-database connections, exposing operational schemas and access keys to the client runtime. This system implements a highly secure, tiered microservices pattern:

```mermaid
graph TD
    A[Flutter Client] -->|HTTPS Requests with Backend JWT| B[Stateless FastAPI Middleware]
    A -->|Offline Mode| C[(Hive Local Cache)]
    B -->|Firebase Token Validation| D[Google Public Certs]
    B -->|Stateless Session Invalidations| E[(Upstash Redis Blacklist)]
    B -->|Dense Spatial RAG Search| F[(Qdrant Cloud Vector DB)]
    B -->|Capacity & Seating Audits| G[(Google Cloud Firestore)]
    B -->|Resilient Failover Route| H[Groq Llama 3 / Gemini 3.1 LLM]
    H -->|Loops Back on Rejection| B
    B -->|Structured Checkpoints List| A
```

---

## 🌟 Key Features

1. **Secure Tiered Authentication**: Exchanges Firebase ID tokens for custom server-signed JWT tokens using Google's public certificates. Active sessions are revoked statelessly via an Upstash Redis blacklist.
2. **LangGraph Multi-Agent Reasoning**: Orchestrates a 2-node graph with a `Planner` node (Queries Qdrant vector database for RAG context) and a `Validator` node (Audits pricing and capacities against live Firestore vendor configurations, re-routing back to the Planner if checks fail).
3. **Resilient LLM Gateway**: Consumes Groq Llama 3.1 8B Instant $\rightarrow$ falls back to Gemini 3.1 Flash-Lite $\rightarrow$ falls back to local rule-based templated generation, utilizing exponential backoff on HTTP 429 errors.
4. **OpenStreetMap Route Plotting**: Plots sequential checkpoints, connects route coordinates using polylines, and adjusts the camera bounds dynamically using open-source, free OpenStreetMap tiles (`flutter_map`).
5. **Offline-First Caching**: Implements a transparent Hive database local cache. Toggle airplane mode to instantly read cached travel itineraries with visual warning banners. Updates queued while offline synchronize automatically when connectivity recovers.
6. **Mobile Bundle Shrinkage**: Configured Gradle Kotlin DSL to run ABI Splitting and ProGuard class-shrinking, keeping release sizes under 15 MB.

---

## 📂 Project Structure

```plaintext
smart_tourism/
├── android/                   # Android build pipelines (split release, ProGuard)
├── backend/                   # FastAPI stateless middleware microservices
│   ├── app/
│   │   ├── agents/            # LangGraph routing, travel graph, LLM failover gateway
│   │   ├── api/               # Endpoint controllers (JWT auth, Pydantic itineraries)
│   │   ├── core/              # Config, security dependencies, Redis blacklist
│   │   ├── services/          # Real Qdrant spatial searches, Firestore capacity checks
│   │   └── main.py            # ASGI application startup
│   ├── scripts/               # Standalone database seeders
│   └── tests/                 # Complete Pytest unit and integration test suite
├── lib/                       # Flutter client source code (Riverpod state, Hive cache)
│   ├── models/                # Checkpoint & Itinerary serialized data models
│   ├── screens/               # Stepper timeline chatbot UI, Google Maps page
│   └── services/              # Offline synchronizers, backend auth helpers
└── pubspec.yaml               # Client package dependencies
```

---

## 🚀 Setup & Deployment

Detailed steps to boot and test the entire system are provided below:

### 1. Backend Secrets Configuration
Copy the template configuration file to configure secrets:
```bash
cd backend
cp .env.example .env
```
Open `backend/.env` and enter your credentials (see [Secrets Guide](file:///C:/Users/malav/.gemini/antigravity/brain/e06c7015-c591-4182-84a9-e3e3a454f92a/deployment_secrets_guide.md) for instructions on how to get them):
* `QDRANT_HOST` & `QDRANT_API_KEY` (Qdrant Cloud free cluster)
* `GEMINI_API_KEY` (Google AI Studio)
* `GROQ_API_KEY` (Groq Developer Console)
* `REDIS_URL` (Upstash serverless Redis)
* `FIREBASE_PROJECT_ID` (Firebase developer console)

### 2. Standalone Vector Seeding
Seed your Qdrant Vector database with real Uttarakhand tourism checkpoints:
```bash
python scripts/seed_qdrant.py
```

### 3. Running Backend Tests
Execute the Pytest suite to verify the authentication endpoints, Qdrant payload schemas, and LangGraph planner/validator re-routing:
```bash
pytest tests/
```

### 4. Running the Backend Server
```bash
uvicorn app.main:app --host 0.0.0.0 --port 7860 --reload
```
Open `http://127.0.0.1:7860/docs` in your browser to inspect and interact with the Swagger API documentation.

### 5. Client Android Configuration
1. Open `android/app/src/main/AndroidManifest.xml` and insert your Google Maps API Key:
   ```xml
   <meta-data 
       android:name="com.google.android.geo.API_KEY"
       android:value="YOUR_GOOGLE_MAPS_API_KEY"/>
   ```
2. Place your Firebase app configuration file `google-services.json` inside the `android/app/` directory.

### 6. Booting the Flutter App
Run the Flutter client in release mode to verify ABI splits and shrinking optimizations:
```bash
flutter run --release
```
