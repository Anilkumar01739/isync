use std::{
    collections::VecDeque,
    env,
    net::SocketAddr,
    sync::Arc,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use axum::{
    Json, Router,
    extract::{
        Path, State,
        ws::{Message, WebSocket, WebSocketUpgrade},
    },
    http::StatusCode,
    response::IntoResponse,
    routing::get,
};
use dashmap::DashMap;
use futures_util::{SinkExt, StreamExt};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tokio::sync::{RwLock, broadcast};
use tower_http::cors::{Any, CorsLayer};
use tracing::{info, warn};

const MAX_CHAT_HISTORY: usize = 100;
const ROOM_TTL_MS: i64 = 2 * 60 * 60 * 1000; // 2 hours after last activity when empty

fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as i64
}

#[derive(Debug, Clone, Serialize, Deserialize)]
struct RoomState {
    room_id: String,
    room: Value,
    is_playing: bool,
    position_seconds: f64,
    /// Monotonically increasing sequence number for playback events.
    /// Clients ignore any playback event with seq < last applied seq.
    seq: u64,
    /// Server timestamp (ms) when position_seconds was recorded.
    playback_updated_at_ms: i64,
    last_activity_ms: i64,
    chats: VecDeque<Value>,
}

impl RoomState {
    fn new(room_id: String, room: Value) -> Self {
        let now = now_ms();
        let is_playing = room
            .get("playbackState")
            .and_then(|v| v.as_str())
            .map(|s| s == "playing")
            .unwrap_or(false);
        let position_seconds = room
            .get("playbackPositionSeconds")
            .and_then(|v| v.as_f64())
            .unwrap_or(0.0);

        Self {
            room_id,
            room,
            is_playing,
            position_seconds,
            seq: 1,
            playback_updated_at_ms: now,
            last_activity_ms: now,
            chats: VecDeque::new(),
        }
    }

    /// Computes the live playback position at the current server timestamp.
    fn authoritative_position(&self, at_ms: i64) -> f64 {
        if !self.is_playing {
            return self.position_seconds.max(0.0);
        }
        let elapsed_sec = ((at_ms - self.playback_updated_at_ms).max(0) as f64) / 1000.0;
        (self.position_seconds + elapsed_sec).max(0.0)
    }

    fn snapshot_json(&self) -> Value {
        let now = now_ms();
        let pos = self.authoritative_position(now);
        let mut room_obj = self.room.clone();
        if let Some(map) = room_obj.as_object_mut() {
            map.insert(
                "playbackState".to_string(),
                json!(if self.is_playing { "playing" } else { "paused" }),
            );
            map.insert("playbackPositionSeconds".to_string(), json!(pos));
            map.insert("updatedAt".to_string(), json!(now));
        }

        json!({
            "type": "snapshot",
            "roomId": self.room_id,
            "room": room_obj,
            "isPlaying": self.is_playing,
            "position": pos,
            "seq": self.seq,
            "serverTimeMs": now,
            "chats": self.chats,
        })
    }
}

struct RoomEntry {
    state: RwLock<RoomState>,
    tx: broadcast::Sender<String>,
}

impl RoomEntry {
    fn new(room_id: String, room: Value) -> Self {
        let (tx, _) = broadcast::channel(256);
        Self {
            state: RwLock::new(RoomState::new(room_id, room)),
            tx,
        }
    }

    fn broadcast_json(&self, payload: &Value) {
        if let Ok(text) = serde_json::to_string(payload) {
            let _ = self.tx.send(text);
        }
    }
}

#[derive(Clone, Default)]
struct AppState {
    rooms: Arc<DashMap<String, Arc<RoomEntry>>>,
}

impl AppState {
    fn get_or_create_room(&self, raw_id: &str) -> Arc<RoomEntry> {
        let clean_id = normalize_room_id(raw_id);
        self.rooms
            .entry(clean_id.clone())
            .or_insert_with(|| {
                Arc::new(RoomEntry::new(
                    clean_id.clone(),
                    json!({ "roomId": clean_id }),
                ))
            })
            .clone()
    }
}

fn normalize_room_id(raw: &str) -> String {
    raw.trim().to_uppercase()
}

#[derive(Debug, Deserialize)]
struct CreateRoomRequest {
    #[serde(alias = "roomId")]
    room_id: String,
    #[serde(default)]
    room: Option<Value>,
}

async fn health(State(state): State<AppState>) -> impl IntoResponse {
    Json(json!({
        "status": "ok",
        "service": "gk-cinema-backend",
        "activeRooms": state.rooms.len(),
        "serverTimeMs": now_ms(),
    }))
}

async fn list_rooms(State(state): State<AppState>) -> impl IntoResponse {
    let mut rooms = Vec::new();
    for entry in state.rooms.iter() {
        let guard = entry.value().state.read().await;
        rooms.push(guard.snapshot_json());
    }
    Json(json!({ "rooms": rooms }))
}

async fn create_room(
    State(state): State<AppState>,
    Json(req): Json<CreateRoomRequest>,
) -> impl IntoResponse {
    let clean_id = normalize_room_id(&req.room_id);
    if clean_id.is_empty() {
        return (
            StatusCode::BAD_REQUEST,
            Json(json!({ "error": "roomId is required" })),
        );
    }

    let room_value = req.room.unwrap_or_else(|| json!({ "roomId": clean_id }));
    let entry = Arc::new(RoomEntry::new(clean_id.clone(), room_value));
    let snapshot = entry.state.read().await.snapshot_json();
    state.rooms.insert(clean_id.clone(), entry);
    info!(room_id = %clean_id, "Room created");

    (StatusCode::CREATED, Json(snapshot))
}

async fn get_room(
    State(state): State<AppState>,
    Path(room_id): Path<String>,
) -> impl IntoResponse {
    let clean_id = normalize_room_id(&room_id);
    match state.rooms.get(&clean_id) {
        Some(entry) => {
            let snapshot = entry.state.read().await.snapshot_json();
            (StatusCode::OK, Json(snapshot))
        }
        None => (
            StatusCode::NOT_FOUND,
            Json(json!({ "error": "Room not found" })),
        ),
    }
}

async fn delete_room(
    State(state): State<AppState>,
    Path(room_id): Path<String>,
) -> impl IntoResponse {
    let clean_id = normalize_room_id(&room_id);
    if let Some((_, entry)) = state.rooms.remove(&clean_id) {
        entry.broadcast_json(&json!({
            "type": "room_removed",
            "roomId": clean_id,
            "serverTimeMs": now_ms(),
        }));
        info!(room_id = %clean_id, "Room deleted");
        (StatusCode::OK, Json(json!({ "deleted": true, "roomId": clean_id })))
    } else {
        (
            StatusCode::NOT_FOUND,
            Json(json!({ "error": "Room not found" })),
        )
    }
}

async fn ws_handler(
    ws: WebSocketUpgrade,
    State(state): State<AppState>,
    Path(room_id): Path<String>,
) -> impl IntoResponse {
    let clean_id = normalize_room_id(&room_id);
    ws.on_upgrade(move |socket| handle_socket(socket, state, clean_id))
}

async fn handle_socket(socket: WebSocket, state: AppState, room_id: String) {
    let entry = state.get_or_create_room(&room_id);
    let mut rx = entry.tx.subscribe();
    let (mut sender, mut receiver) = socket.split();

    // Send immediate authoritative snapshot upon connection
    let initial_snapshot = {
        let mut guard = entry.state.write().await;
        guard.last_activity_ms = now_ms();
        guard.snapshot_json()
    };
    if let Ok(text) = serde_json::to_string(&initial_snapshot) {
        if sender.send(Message::Text(text.into())).await.is_err() {
            return;
        }
    }

    info!(room_id = %room_id, "WebSocket client connected");

    // Task forwarding room broadcasts -> client socket
    let mut send_task = tokio::spawn(async move {
        while let Ok(msg) = rx.recv().await {
            if sender.send(Message::Text(msg.into())).await.is_err() {
                break;
            }
        }
    });

    // Task reading client messages -> updating room state -> broadcasting
    let entry_for_recv = entry.clone();
    let room_id_for_recv = room_id.clone();
    let mut recv_task = tokio::spawn(async move {
        while let Some(Ok(message)) = receiver.next().await {
            let text = match message {
                Message::Text(t) => t,
                Message::Close(_) => break,
                Message::Ping(_) | Message::Pong(_) | Message::Binary(_) => continue,
            };

            let Ok(event) = serde_json::from_str::<Value>(&text) else {
                warn!(room_id = %room_id_for_recv, "Ignored invalid JSON message");
                continue;
            };

            let event_type = event
                .get("type")
                .and_then(|v| v.as_str())
                .unwrap_or_default();
            let now = now_ms();

            match event_type {
                "ping" => {
                    entry_for_recv.broadcast_json(&json!({
                        "type": "pong",
                        "clientTimeMs": event.get("clientTimeMs"),
                        "serverTimeMs": now,
                    }));
                }
                "playback_sync" => {
                    let is_playing = event
                        .get("isPlaying")
                        .and_then(|v| v.as_bool())
                        .unwrap_or(false);
                    let position = event
                        .get("position")
                        .and_then(|v| v.as_f64())
                        .unwrap_or(0.0)
                        .max(0.0);
                    let actor_id = event.get("actorId").cloned().unwrap_or(Value::Null);

                    let payload = {
                        let mut guard = entry_for_recv.state.write().await;
                        guard.seq += 1;
                        guard.is_playing = is_playing;
                        guard.position_seconds = position;
                        guard.playback_updated_at_ms = now;
                        guard.last_activity_ms = now;

                        if let Some(map) = guard.room.as_object_mut() {
                            map.insert(
                                "playbackState".to_string(),
                                json!(if is_playing { "playing" } else { "paused" }),
                            );
                            map.insert("playbackPositionSeconds".to_string(), json!(position));
                            map.insert("updatedAt".to_string(), json!(now));
                        }

                        json!({
                            "type": "playback_sync",
                            "roomId": guard.room_id,
                            "isPlaying": is_playing,
                            "position": position,
                            "seq": guard.seq,
                            "actorId": actor_id,
                            "serverTimeMs": now,
                        })
                    };

                    entry_for_recv.broadcast_json(&payload);
                }
                "room_state" => {
                    let payload = {
                        let mut guard = entry_for_recv.state.write().await;
                        guard.last_activity_ms = now;
                        guard.seq += 1;

                        if let Some(new_room) = event.get("room") {
                            guard.room = new_room.clone();
                            if let Some(pb_state) = new_room.get("playbackState").and_then(|v| v.as_str()) {
                                guard.is_playing = pb_state == "playing";
                            }
                            if let Some(pos) = new_room.get("playbackPositionSeconds").and_then(|v| v.as_f64()) {
                                guard.position_seconds = pos.max(0.0);
                                guard.playback_updated_at_ms = now;
                            }
                        }

                        json!({
                            "type": "room_state",
                            "roomId": guard.room_id,
                            "room": guard.room,
                            "isPlaying": guard.is_playing,
                            "position": guard.authoritative_position(now),
                            "seq": guard.seq,
                            "serverTimeMs": now,
                        })
                    };

                    entry_for_recv.broadcast_json(&payload);
                }
                "chat_message" => {
                    if let Some(chat) = event.get("chat") {
                        let mut guard = entry_for_recv.state.write().await;
                        guard.last_activity_ms = now;
                        guard.chats.push_back(chat.clone());
                        while guard.chats.len() > MAX_CHAT_HISTORY {
                            guard.chats.pop_front();
                        }
                        let payload = json!({
                            "type": "chat_message",
                            "roomId": guard.room_id,
                            "chat": chat,
                            "serverTimeMs": now,
                        });
                        drop(guard);
                        entry_for_recv.broadcast_json(&payload);
                    }
                }
                "reaction" => {
                    if let Some(reaction) = event.get("reaction") {
                        let mut guard = entry_for_recv.state.write().await;
                        guard.last_activity_ms = now;
                        let room_id = guard.room_id.clone();
                        drop(guard);
                        entry_for_recv.broadcast_json(&json!({
                            "type": "reaction",
                            "roomId": room_id,
                            "reaction": reaction,
                            "serverTimeMs": now,
                        }));
                    }
                }
                "video_change" => {
                    let payload = {
                        let mut guard = entry_for_recv.state.write().await;
                        guard.last_activity_ms = now;
                        guard.seq += 1;
                        guard.position_seconds = 0.0;
                        guard.is_playing = true;
                        guard.playback_updated_at_ms = now;

                        if let Some(video) = event.get("video") {
                            if let Some(map) = guard.room.as_object_mut() {
                                map.insert("video".to_string(), video.clone());
                                map.insert("playbackState".to_string(), json!("playing"));
                                map.insert("playbackPositionSeconds".to_string(), json!(0.0));
                                map.insert("updatedAt".to_string(), json!(now));
                            }
                        }

                        json!({
                            "type": "video_change",
                            "roomId": guard.room_id,
                            "video": event.get("video"),
                            "isPlaying": true,
                            "position": 0.0,
                            "seq": guard.seq,
                            "serverTimeMs": now,
                        })
                    };
                    entry_for_recv.broadcast_json(&payload);
                }
                _ => {
                    // Forward unknown custom room events cleanly
                    let mut forward = event;
                    if let Some(map) = forward.as_object_mut() {
                        map.insert("serverTimeMs".to_string(), json!(now));
                    }
                    entry_for_recv.broadcast_json(&forward);
                }
            }
        }
    });

    tokio::select! {
        _ = (&mut send_task) => recv_task.abort(),
        _ = (&mut recv_task) => send_task.abort(),
    }

    info!(room_id = %room_id, "WebSocket client disconnected");
}

fn spawn_room_cleanup(state: AppState) {
    tokio::spawn(async move {
        let mut interval = tokio::time::interval(Duration::from_secs(600));
        loop {
            interval.tick().await;
            let cutoff = now_ms() - ROOM_TTL_MS;
            let mut to_remove = Vec::new();
            for item in state.rooms.iter() {
                if item.value().tx.receiver_count() == 0 {
                    let guard = item.value().state.read().await;
                    if guard.last_activity_ms < cutoff {
                        to_remove.push(item.key().clone());
                    }
                }
            }
            for id in to_remove {
                state.rooms.remove(&id);
                info!(room_id = %id, "Cleaned up inactive room");
            }
        }
    });
}

#[tokio::main]
async fn main() {
    tracing_subscriber::fmt()
        .with_env_filter(
            env::var("RUST_LOG").unwrap_or_else(|_| "gk_cinema_backend=info,tower_http=info".into()),
        )
        .init();

    let state = AppState::default();
    spawn_room_cleanup(state.clone());

    let cors = CorsLayer::new()
        .allow_origin(Any)
        .allow_methods(Any)
        .allow_headers(Any);

    let app = Router::new()
        .route("/", get(health))
        .route("/health", get(health))
        .route("/api/rooms", get(list_rooms).post(create_room))
        .route("/api/rooms/{room_id}", get(get_room).delete(delete_room))
        .route("/ws/{room_id}", get(ws_handler))
        .layer(cors)
        .with_state(state);

    let port: u16 = env::var("PORT")
        .ok()
        .and_then(|p| p.parse().ok())
        .unwrap_or(8080);
    let addr = SocketAddr::from(([0, 0, 0, 0], port));

    info!(%addr, "GK Cinema Rust backend listening");
    let listener = tokio::net::TcpListener::bind(addr)
        .await
        .expect("Failed to bind TCP listener");
    axum::serve(listener, app).await.expect("Server error");
}
