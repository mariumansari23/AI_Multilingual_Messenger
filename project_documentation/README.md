# AI Multilingual Messenger — Documentation Index

Welcome to the architectural specification for **AI Multilingual Messenger**, a cross-language mobile chat application built with **Flutter** and **Firebase**, designed as a university semester capstone project for Mobile Application Development (MAD).

---

## 1. Document Navigation

| File | Title | Description |
| :--- | :--- | :--- |
| **[`01_project_requirements.md`](file:///c:/MAD%20project/AI_Multilingual_Messenger/project_documentation/01_project_requirements.md)** | Project Requirements | Functional, non-functional, realistic performance expectations, hardware constraints, and testing needs. |
| **[`02_features_and_user_roles.md`](file:///c:/MAD%20project/AI_Multilingual_Messenger/project_documentation/02_features_and_user_roles.md)** | Features & User Roles | User personas, role matrix, multi-language selection flows, live speech recording, and audio workflows. |
| **[`03_recommended_tech_stack.md`](file:///c:/MAD%20project/AI_Multilingual_Messenger/project_documentation/03_recommended_tech_stack.md)** | Recommended Tech Stack | Flutter, Firebase, Google ML Kit (50+ on-device languages), live STT concurrency caveats, and storage architecture. |
| **[`04_system_architecture.md`](file:///c:/MAD%20project/AI_Multilingual_Messenger/project_documentation/04_system_architecture.md)** | System Architecture | BaaS topology, clean layered architecture, dynamic RTL/LTR formatting, and real-device testing checklist. |
| **[`05_firebase_database_structure.md`](file:///c:/MAD%20project/AI_Multilingual_Messenger/project_documentation/05_firebase_database_structure.md)** | Database & Storage Schema | Firestore NoSQL data models, Storage organization, and hardened participant-only Security Rules. |
| **[`06_required_apis_and_services.md`](file:///c:/MAD%20project/AI_Multilingual_Messenger/project_documentation/06_required_apis_and_services.md)** | APIs, Services & Billing | Transparent breakdown of Spark vs. Blaze plans, budget alert clarifications, Supabase verification needs, and STT realities. |
| **[`07_development_phases.md`](file:///c:/MAD%20project/AI_Multilingual_Messenger/project_documentation/07_development_phases.md)** | Development Roadmap | 7-phase step-by-step implementation plan including an explicit Real-Device Testing Matrix for viva defense. |

---

## 2. Project Overview & Architectural Boundaries

- **Target Platform:** Android (API Level 21+).
- **Core Vision:** Enabling cross-lingual communication between speakers of diverse languages (e.g., English, Urdu, Arabic, French, German, Spanish, and others supported by the on-device translation engine).
- **Text Translation Engine:** Google ML Kit On-Device Translation supporting **50+ languages**. Employs English as an intermediate pivot representation for non-English pairs. Translation quality is semantic and varies depending on the specific language pair and sentence structure.
- **Speech Recognition Engine:** Platform-dependent live speech-to-text (`speech_to_text`) operating during live microphone recording. Language availability depends on device-installed speech services. Simultaneous microphone access between audio recording and STT is an implementation approach that **must be verified on physical Android hardware**, with automatic fallback if hardware audio locks occur.
- **Firebase Infrastructure & Billing Reality:**
  - **Firebase Authentication & Cloud Firestore:** Fully operational on Firebase's free **Spark plan** (no credit card required).
  - **Firebase Cloud Storage (Audio Notes):** Requires the pay-as-you-go **Blaze plan** (requiring a linked credit card/billing account) to provision a Cloud Storage bucket. Note that Google Cloud budget alerts are **notification triggers only, not hard spending caps**.
  - **Zero-Credit-Card Alternative:** Supabase Storage free tier (subject to verification of current quotas and inactivity pausing terms immediately prior to implementation) or local demonstration caching.
