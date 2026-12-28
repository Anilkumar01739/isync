# GK Cinema Rust Backend

Ultra-fast real-time sync server built with **Rust (`Axum` + `Tokio` + `WebSockets`)** and ready to deploy on **Render**.

## Endpoints
- `GET /health` — Health check (`activeRooms`, `serverTimeMs`)
- `GET /api/rooms` — List active rooms
- `POST /api/rooms` — Create room (`{ "roomId": "GK1234", "room": { ... } }`)
- `GET /api/rooms/{room_id}` — Get room snapshot with authoritative playback position
- `DELETE /api/rooms/{room_id}` — End room and broadcast `room_removed`
- `GET /ws/{room_id}` — Real-time WebSocket (`snapshot`, `playback_sync`, `room_state`, `video_change`, `chat_message`, `reaction`, `ping`/`pong`)

## Run Locally
```bash
cd backend
cargo run --release
```
Server starts on `http://0.0.0.0:8080`.

## Deploy on Render (2 minutes)
1. Push this repo to **GitHub**.
2. Go to [render.com](https://render.com) → **New +** → **Web Service** (or **Blueprint** to auto-read `backend/render.yaml`).
3. Select your repository:
   - **Root Directory:** `backend`
   - **Runtime:** `Docker`
   - **Health Check Path:** `/health`
4. Click **Create Web Service**.
5. Once live, copy your Render URL (e.g. `https://gk-cinema-backend.onrender.com`) and set it in Flutter `RustRoomSync` (`wss://gk-cinema-backend.onrender.com`).
