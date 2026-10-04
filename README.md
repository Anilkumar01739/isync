# 🎬 GK Cinema

> **"Your Private Cinema • Watch Together. Feel Together."**

A private cinema and watch-together Flutter application that enables synchronized remote viewing with small private groups.

---

## 🌟 Core Highlights

1. **📁 Upload & Stream**:
   - Upload authorized local videos (`MP4`, `MKV`, `MOV`, `AVI`).
   - Real-time simulated & network upload progress, transcoding indicator, and storage library.
   - Built-in open-source sample movies (*Big Buck Bunny*, *Tears of Steel*, *Sintel*, *Elephants Dream*) ready for immediate screening without downloading gigabytes.

2. **▶️ YouTube Integration**:
   - Official YouTube player playback integration.
   - Curated movie trailers & cinema showcases with categories (`All`, `Movies`, `Music`, `Trailers`).
   - Direct search or paste YouTube links / 11-char video IDs.

3. **🍿 Capacity-Enforced Cinema Rooms**:
   - Choose room viewer limits:
     - **2 people** (Intimate watch party)
     - **3 people** (Small private group)
     - **Unlimited** (Open community screening)
   - Strict capacity enforcement during join: displays *"Room is full. The maximum number of viewers has been reached."* when capacity is reached.

4. **⚡ Synchronization & Theater Mode**:
   - Dark cinematic theater player with master host playback authority.
   - Synced **Play**, **Pause**, **Seek**, **Rewind 10s (⏪)**, and **Forward 10s (⏩)**.
   - Participant playback drift compensation.
   - Live in-theater sliding chat panel.
   - Animated floating emoji reactions (`❤️`, `🔥`, `😂`, `😮`, `😭`, `👍`, `👎`) bursting dynamically over video.

5. **🔄 Instant Multi-User Simulation**:
   - Fast role switcher in the profile and login screen between **Host (Anil)** and **Guest (Sarah)** to test live multi-user watch parties and room capacity enforcement on a single device without having to create multiple physical accounts.

---

## 🏗️ Architecture & State Management

- **Framework**: Flutter (Dart 3)
- **State Management**: [Flutter Riverpod](https://riverpod.dev) (`Notifier`, `StreamProvider`, `Provider`)
- **UI/UX**: Custom Cinematic Dark Theme (Outfit + Inter typography, glowing red accents `#E50914`, elevated surfaces)
- **Backend Mode**: **Hybrid Reactive Core**
  - Active in-memory broadcast stream engine ensuring zero setup lag and immediate out-of-the-box operation.
  - Pluggable Firebase service models (`users`, `videos`, `rooms`, `members`, `messages`, `reactions`, `watchHistory`) ready for Firestore.

---

## 🚀 Getting Started

### Prerequisites
- Flutter SDK 3.44.2+
- Dart 3.12+

### Running the App
```bash
# 1. Get dependencies
flutter pub get

# 2. Run test suite
flutter test

# 3. Launch on Android / Emulator / Windows / Web
flutter run
```

---

## 📱 Navigation Hierarchy

```
🏠 Home Shell
 ├── 🏠 Home Dashboard (Source picker, active rooms, quick join/create)
 ├── 🎬 My Videos (Personal uploaded library, preview, create room)
 ├── 🍿 Rooms (Join room with code, capacity check, active rooms)
 ├── 🕘 History (Watch history, stopped timestamps, replay)
 └── 👤 Profile (User stats, simulation role switcher, Firebase status)
```

---

## 🔥 Connecting Live Firebase (Optional)

To connect your own Firebase project:
1. Run `flutterfire configure --project=<your-firebase-project-id>`.
2. Place `google-services.json` inside `android/app/`.
3. In `lib/core/services/firebase_config.dart`, uncomment `Firebase.initializeApp()`.
