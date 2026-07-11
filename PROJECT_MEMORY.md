# 🧠 Project Memory: Smart Tourism Agentic Assistant

This document serves as a permanent architectural and contextual memory for AI developers and agents working on the **Smart Tourism** codebase. It contains critical insights, implementation details, data flows, and code patterns to ensure continuity, prevent regressions, and accelerate development.

---

## 🏛️ Project Overview & Goals

**Smart Tourism** is a secure, tiered, offline-first mobile travel assistant designed to operate on extremely constrained developer hardware with a **zero-cost (₹0) operational budget**. All heavy processing, vector database lookups, and AI reasoning are offloaded to cloud free tiers.

### Key Objectives
*   **Zero Infrastructure Costs**: Runs entirely on permanent free tiers: Qdrant Cloud (vector storage), Upstash (serverless Redis), Groq LPU (inference), Google Gemini API (fallback & embeddings), and Firebase Free Tier.
*   **Security & Decoupling**: Prevents client-side database manipulation by proxying all requests through a stateless FastAPI middleware, protecting backend API keys and Firestore rules.
*   **Offline Resilience**: Implements seamless offline read capabilities (via Hive caching) and queue-and-sync mechanisms (syncing offline itinerary writes once internet connectivity is restored).
*   **Agentic Orchestration**: Uses LangGraph to manage a self-correcting travel-planning state machine that audits itineraries against live vendor configurations.

---

## 🛠️ Technology Stack

| Domain | Technology / Library | Usage & Purpose |
| :--- | :--- | :--- |
| **Frontend Mobile Client** | Flutter (Dart SDK ^3.9.2) | Cross-platform client for Tourists, Artists, and Admins. |
| **Backend Middleware** | Python 3 + FastAPI (0.111.0) | High-performance, stateless REST API gateway. |
| **State Management** | Flutter Riverpod (2.5.1) | Declarative state management and provider caching on client. |
| **Client Local DB / Cache** | Hive (1.1.0) + `hive_flutter` | Lightweight, synchronous Key-Value offline storage for itineraries and JWTs. |
| **Cloud Database** | Google Cloud Firestore | Primary system of record for user profiles, vendor capacities, and itinerary backups. |
| **Vector Storage** | Qdrant Cloud (qdrant-client 1.9.1) | Cloud-hosted vector similarity search using Binary Quantization (BQ). |
| **Cache & Session Store** | Upstash Redis (redis-py 5.0.4) | Serverless Redis for statelessly tracking JWT blacklists. |
| **AI Agentic Orchestration** | LangGraph (0.0.60) | Custom 2-node self-healing state-machine (`Planner` $\rightarrow$ `Validator` $\rightarrow$ feedback). |
| **LLMs (Primary Inference)** | Groq API (`llama-3.1-8b-instant`) | Fast, low-latency, zero-cost primary planner model. |
| **LLMs (Embedding & Fallback)** | Gemini API (`gemini-1.5-flash`, `text-embedding-004`) | High-dimensional embedding generator and secondary failover LLM. |

---

## 🔄 Core Architectural Flows

### 1. Token Exchange & Session Blacklist Authentication

To keep the middleware stateless and secure, the client exchanges Firebase credentials for custom backend JWTs:

```mermaid
sequenceDiagram
    autonumber
    participant Client as Flutter Client (Hive)
    participant API as FastAPI Middleware
    participant Google as Google Public Certificates
    participant Redis as Upstash Redis (Blacklist)

    Note over Client,API: Login / Initialization Flow
    Client->>API: POST /api/v1/auth/login (Body: firebase_token)
    API->>Google: Fetch current certs (RS256 validation)
    Google-->>API: Public cert keys
    API->>API: Decode & verify firebase token
    API->>API: Sign custom JWT token (HS256 with 2-hour expiry)
    API-->>Client: Returns JWT (HttpOnly cookie / response body)
    Client->>Client: Cache JWT in Hive (backend_jwt)

    Note over Client,API: Authenticated Request Flow
    Client->>API: Request with Header "Authorization: Bearer <JWT>"
    API->>Redis: GET blacklist:<JWT>
    alt Token is Blacklisted
        Redis-->>API: "revoked"
        API-->>Client: 401 Unauthorized (Session Expired/Revoked)
    else Token is Clean
        Redis-->>API: None
        API->>API: Decode JWT & execute operation
        API-->>Client: 200 OK Response
    end

    Note over Client,API: Logout Flow
    Client->>API: POST /api/v1/auth/logout
    API->>API: Calculate remaining token TTL
    API->>Redis: SETEX blacklist:<JWT> (TTL, "revoked")
    API-->>Client: 200 OK + Delete Cookie
    Client->>Client: Delete cached 'backend_jwt' in Hive
```

### 2. LangGraph Agent Planner & Validator Loop

The itinerary generator is structured as a two-node LangGraph cyclic graph that validates coordinates, costs, and availability against live Firestore databases:

```mermaid
graph TD
    Start([Receive Post Query]) --> Init[Create Initial GraphState]
    Init --> Planner[Planner Node<br/>1. Fetch matches from Qdrant RAG<br/>2. Prompt LLM to draft JSON itinerary]
    Planner --> Validator[Validator Node<br/>1. Query Firestore for vendor availability<br/>2. Audit budget limits]
    Validator --> Router{Router Logic}
    Router -- Invalid & Iterations < 3 --> Loopback[Add Feedback to state.validation_errors]
    Loopback --> Planner
    Router -- Valid OR Iterations >= 3 --> Return[Return ItineraryResponse]
    Return --> End([Return to Client])
```

### 3. Resilient LLM Gateway (Failover Strategy)

Text generation logic implements a resilient failover cascade with exponential backoff on rate limits:

```mermaid
graph TD
    Start[Generate Text Request] --> CheckGroq{Groq Key Configured?}
    CheckGroq -- Yes --> QueryGroq[Query Groq Llama-3.1-8b-instant]
    CheckGroq -- No --> CheckGemini
    QueryGroq -- HTTP 200 (Success) --> Return[Return Content]
    QueryGroq -- HTTP 429 / Fail --> RetryGroq{Retried 3 times?}
    RetryGroq -- No --> WaitGroq[Wait with Exponential Backoff] --> QueryGroq
    RetryGroq -- Yes --> CheckGemini{Gemini Key Configured?}
    
    CheckGemini -- Yes --> QueryGemini[Query Gemini-1.5-flash]
    CheckGemini -- No --> QueryMock[Generate Local Mock JSON]
    QueryGemini -- HTTP 200 (Success) --> Return
    QueryGemini -- HTTP 429 / Fail --> RetryGemini{Retried 3 times?}
    RetryGemini -- No --> WaitGemini[Wait with Exponential Backoff] --> QueryGemini
    RetryGemini -- Yes --> QueryMock
    
    QueryMock --> Return
```

### 4. Offline-First Caching & Syncing

The app behaves gracefully under poor network conditions:

*   **Reads**: Every successful itinerary query from FastAPI is cached in Hive (`itineraries_cache` box) using a compound key: `${destination}_${budgetTier}_${durationDays}`. If the network call fails, Hive loads the cached data seamlessly and shows a warning banner: *"Running in Offline Mode. Cached route rendered."*
*   **Writes**: Offline creations are appended to `pending_sync_queue` in Hive. The service executes an asynchronous connectivity lookup (`InternetAddress.lookup('google.com')`). If online, it pushes the queued records to Firebase Firestore and flushes the queue.

---

## 📂 Repository File Map

### Client Codebase (`lib/`)

```plaintext
lib/
├── models/
│   ├── booking_model.dart            # Model for shop reservations
│   ├── itinerary.dart                # Parent itinerary class (deserializes API answers)
│   ├── itinerary_item.dart           # Checkpoint model (holds name, coordinates, cost, time slot)
│   ├── shop_model.dart               # Vendor shop entity mapping Firestore collections
│   └── user_model.dart               # Local profile details
├── screens/
│   ├── admin/                        # Admin workflows
│   │   ├── admin_booking_page.dart
│   │   ├── admin_dashboard_page.dart # Admin views of feedback and operational logs
│   │   ├── admin_feedback_answers_page.dart
│   │   ├── admin_feedback_questions_page.dart
│   │   └── admin_home_page.dart
│   ├── artist/                       # Vendor / Artist screens
│   │   ├── add_shop_page.dart        # Seeds new Firestore shops (categories: sightseeing, spiritual, etc.)
│   │   ├── artist_booking_page.dart  # Manage reservations
│   │   ├── artist_feedback_page.dart
│   │   ├── artist_home_page.dart
│   │   ├── artist_payment_page.dart
│   │   └── shop_details_page.dart
│   ├── maps/                         # Map coordinates plotting screens
│   │   ├── base_map_widget.dart      # Generic map canvas
│   │   ├── itinerary_map_page.dart   # Interactive Google Maps plotting of the planned route
│   │   └── pick_location_page.dart   # Interactive location-picker sheet
│   ├── user/                         # Tourist specific screens
│   │   ├── itinerary/
│   │   │   ├── create_itinerary_page.dart
│   │   │   ├── itinerary_details_page.dart
│   │   │   ├── select_itinerary_sheet.dart
│   │   │   └── tourist_itinerary_page.dart
│   │   ├── tourist_booking_page.dart
│   │   ├── user_feedback_page.dart
│   │   └── user_home_page.dart
│   ├── chatbot_page.dart             # Conversational AI input panel (RAG query trigger)
│   ├── edit_profile_page.dart
│   ├── login_register_page.dart      # Combines user login and sign-up with roles selection
│   ├── map_page.dart                 # High-level map portal
│   └── profile_page.dart
├── services/
│   ├── auth_service.dart             # Core Firebase Auth wrapper interface
│   ├── backend_auth_service.dart     # Firebase-to-JWT token exchange service & local token cache
│   ├── cloudinary_service.dart       # Image media upload service
│   ├── db_service.dart               # Firestore collection utilities
│   ├── itinerary_cache_service.dart  # Handles Hive local caching, offline sync & Firestore backup
│   └── storage_service.dart          # Local filesystem access
├── utils/
│   └── app_theme.dart                # Application custom styling configurations
├── widget_tree.dart                  # Core navigation router; splits views based on Firebase roles
└── main.dart                         # Entry point (initializes Firebase, Hive boxes, and Riverpod)
```

### Backend Middleware (`backend/`)

```plaintext
backend/
├── app/
│   ├── agents/
│   │   ├── __init__.py
│   │   ├── llm_client.py             # Groq -> Gemini -> Mock cascading LLM client
│   │   └── travel_graph.py           # LangGraph Planner & Validator State Machine
│   ├── api/
│   │   ├── __init__.py
│   │   ├── auth.py                   # /login, /logout, /me endpoint routers (cookie based)
│   │   └── itinerary.py              # /query routing triggers travel graph compilation
│   ├── core/
│   │   ├── __init__.py
│   │   ├── config.py                 # Pydantic Settings parsing .env environment files
│   │   ├── redis.py                  # Upstash Redis connector (blacklisting wrapper)
│   │   └── security.py               # Token verification & JWT encoding helpers
│   ├── services/
│   │   ├── __init__.py
│   │   ├── embeddings.py             # Generates 768-dim vectors using gemini text-embedding-004
│   │   ├── firestore_wrapper.py      # Firestore connection and self-healing DB seeder
│   │   └── qdrant_service.py         # Cosine similarities vector matching with Binary Quantization (BQ)
│   └── main.py                       # FastAPI entry point & CORS configuration
├── scripts/
│   └── seed_qdrant.py                # Standalone script to populate Qdrant Cloud vector indexes
├── tests/
│   ├── __init__.py
│   ├── test_auth.py                  # Integration tests for Firebase-to-JWT cookie exchanges
│   ├── test_graph.py                 # LangGraph planner mock checks & loopback verification
│   └── test_qdrant.py                # Asserts cosine similarity searches against Qdrant mock collections
├── .env.example                      # Template environmental file
└── requirements.txt                  # Python dependencies mapping
```

---

## 🗄️ Database Schemas & Data Models

### Firestore Data Model
*   **Collection: `/users/{uid}`**
    ```json
    {
      "uid": "USER_FIREBASE_UID",
      "email": "tourist@example.com",
      "name": "Alex Traveler",
      "phone": "+919876543210",
      "role": "tourist", // roles: tourist, artist, admin
      "createdAt": "Timestamp",
      "plan": "free",
      "isPaid": false,
      "paidAt": null,
      "planDurationDays": 30
    }
    ```
*   **Collection: `/vendors/{doc_id}`** (Self-healing system automatically seeds documents here when checkups fail to find them)
    *   *Doc ID format*: lowercase string, alphanumeric spaces replaced with underscores (e.g. `har_ki_pauri`).
    ```json
    {
      "name": "Har Ki Pauri",
      "capacity_limit": 50,
      "operating_hours": "08:00 - 18:00",
      "price_estimate": 200.0,
      "category": "sightseeing"
    }
    ```
    *   **Subcollection: `/vendors/{doc_id}/slots/{time_slot}`** (Seeded automatically)
        ```json
        {
          "available_slots": 48,
          "is_operational": true
        }
        ```
*   **Collection: `/itineraries/{itinerary_id}`** (centralized cloud backup)
    ```json
    {
      "touristId": "USER_UID",
      "title": "Trip to Dehradun",
      "budgetTier": "budget",
      "durationDays": 3,
      "totalCost": 450.0,
      "updatedAt": "ServerTimestamp"
    }
    ```
*   **Collection: `/itinerary_items/{doc_id}`**
    ```json
    {
      "itineraryId": "ITINERARY_ID",
      "shopName": "Robber's Cave Dehradun",
      "latitude": 30.3752,
      "longitude": 78.0612,
      "price": 150,
      "timeSlot": "afternoon",
      "category": "attraction",
      "day": 1
    }
    ```

---

## 💡 Key Design Patterns to Remember

### 1. Self-Healing Database Seeding
When checking vendor availability in [firestore_wrapper.py](file:///c:/FlutterProjects/smart_tourism/backend/app/services/firestore_wrapper.py), if a checked attraction or shop does not exist in Firestore, the system **automatically writes it** along with its slots in background. This prevents crashing and seeds templates for administrators to manage.

### 2. Binary Quantization (BQ) for Memory Optimization
In [qdrant_service.py](file:///c:/FlutterProjects/smart_tourism/backend/app/services/qdrant_service.py), the `uttarakhand_tourism` collection is initialized with `BinaryQuantization`. This transforms high-dimensional floating-point vectors into compact binary representations, reducing RAM footprint by **up to 96.8%**, allowing the vector indexes to easily fit into Qdrant Cloud's free tier.

### 3. Graceful LLM Fallback (cascading execution)
If Groq experiences a rate limit (HTTP 429) or is down, [llm_client.py](file:///c:/FlutterProjects/smart_tourism/backend/app/agents/llm_client.py) automatically routes to the Gemini 1.5 Flash model. If both fail or are offline, it falls back to generating a static rule-based JSON template based on the query, avoiding application crashes.

---

## 📋 Standard Developer Commands

### Backend Initialization
```bash
# Navigate to backend directory
cd backend

# Install dependencies
pip install -r requirements.txt

# Run Qdrant index seeding
python scripts/seed_qdrant.py

# Run test suite
pytest tests/

# Boot FastAPI server locally
uvicorn app.main:app --host 127.0.0.1 --port 7860 --reload
```

### Frontend Running
```bash
# From workspace root
flutter pub get

# Run on emulator/device
flutter run
```

---

## 🤖 Guidelines for Future AI Agents

1.  **Aesthetic Principles**: When editing the Flutter views, prioritize rich aesthetics (color gradients, clean timeline widgets, loading feedback card structures, and soft border radiuses). Never use basic default placeholders.
2.  **Stateless Middleware Enforcement**: Do not query Firestore or Firebase Auth directly from the mobile client to handle complex actions like itinerary validation. Always pass requests through the FastAPI gateway via HTTP methods injected with token authentication headers.
3.  **Role Protection**: If adding new UI features, verify that they respect the role logic defined in [widget_tree.dart](file:///c:/FlutterProjects/smart_tourism/lib/widget_tree.dart). Role changes must be written directly to the user's document database on Firestore.
4.  **Preserve Offline Functionality**: When modifying API call routines inside the Flutter client, ensure the changes are wrapped in fallback catch blocks that check the local Hive cache. Do not break the offline warning mechanisms or background sync queues.
5.  **Maintain Strict Exception Catching**: The LangGraph relies on well-formed JSON list strings from LLMs. Always keep the regex-based strip block in the planner node parsing code block to strip markdown characters like ` ```json ` prior to converting to a Python dictionary object.

---

*This document was generated on **July 8, 2026**. Keep it up to date as the project transitions to Phase 2 (Telephony Voice Engine & Twilio integrations).*
