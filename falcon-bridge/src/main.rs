use chrono::NaiveDateTime;
use futures::StreamExt;
use serde::Serialize;
use std::convert::From;
use std::convert::TryFrom;
use tokio::sync::mpsc;
use warp::Filter;

const LOG_PORT: i32 = 5556;
const EVENT_PORT: i32 = 7777;

#[derive(Debug, Serialize, Clone)]
#[repr(C)]
struct FalconSignal {
    timestamp: u64,
    signal: f64,
    threshold: f64,
}

#[derive(Debug, Serialize)]
struct FalconLog {
    level: String,
    timestamp: i64,
    message: String,
}

#[derive(Debug, Serialize)]
enum FalconMessage {
    Log(FalconLog),
    Events(Vec<FalconSignal>),
}

impl From<&[u8]> for FalconSignal {
    fn from(bytes: &[u8]) -> Self {
        let mut timestamp: [u8; 8] = Default::default();
        timestamp.copy_from_slice(&bytes[0..8]);

        let mut sig: [u8; 8] = Default::default();
        sig.copy_from_slice(&bytes[8..16]);

        let mut nal: [u8; 8] = Default::default();
        nal.copy_from_slice(&bytes[16..24]);

        FalconSignal {
            timestamp: u64::from_le_bytes(timestamp),
            signal: f64::from_le_bytes(sig),
            threshold: f64::from_le_bytes(nal),
        }
    }
}

impl TryFrom<&Vec<String>> for FalconLog {
    type Error = String;

    fn try_from(message: &Vec<String>) -> Result<Self, Self::Error> {
        match NaiveDateTime::parse_from_str(message[1].as_str(), "%Y/%m/%d %H:%M:%S") {
            Ok(datetime) => Ok(FalconLog {
                level: message[0].clone(),
                timestamp: datetime.timestamp(),
                message: message[2].clone(),
            }),

            Err(err) => Err(format!("Cannot parse timestamp {}: {}", message[1], err)),
        }
    }
}

fn downsample(buckets: usize, events: Vec<FalconSignal>) -> Vec<FalconSignal> {
    let chunk_size = events.len() / buckets;
    let mut downsampled: Vec<FalconSignal> = events
        .as_slice()
        .chunks(chunk_size)
        .flat_map(|chunk| {
            vec![
                chunk
                    .iter()
                    .max_by(|x, y| x.signal.partial_cmp(&y.signal).unwrap())
                    .unwrap()
                    .clone(),
                chunk
                    .iter()
                    .min_by(|x, y| x.signal.partial_cmp(&y.signal).unwrap())
                    .unwrap()
                    .clone(),
            ]
        })
        .collect();

    downsampled.sort_unstable_by(|a, b| a.timestamp.cmp(&b.timestamp));
    downsampled
}

fn falcon_event_handler(channel: mpsc::UnboundedSender<Result<warp::ws::Message, warp::Error>>) {
    let ctx = zmq::Context::new();
    let logger = ctx.socket(zmq::SUB).unwrap();
    logger
        .connect(format!("tcp://localhost:{}", LOG_PORT).as_str())
        .expect("failed connecting logger");
    logger
        .set_subscribe(b"")
        .expect("failed subscribing logger");

    let event = ctx.socket(zmq::SUB).unwrap();
    event
        .connect(format!("tcp://localhost:{}", EVENT_PORT).as_str())
        .expect("failed to connect events");
    event.set_subscribe(b"").expect("failed subscribing events");

    println!("Waiting for messages...");
    let mut poll_items = [
        logger.as_poll_item(zmq::POLLIN),
        event.as_poll_item(zmq::POLLIN),
    ];
    let mut msg = zmq::Message::new();
    loop {
        zmq::poll(&mut poll_items, -1).unwrap();

        if poll_items[0].is_readable() {
            let envelope: Vec<String> = logger
                .recv_multipart(0)
                .expect("failed receiving multi-part message")
                .into_iter()
                .map(|part| String::from_utf8(part).unwrap())
                .collect();

            match FalconLog::try_from(&envelope) {
                Ok(msg) => match serde_json::to_string(&FalconMessage::Log(msg)) {
                    Ok(json) => channel
                        .send(Ok(warp::ws::Message::text(json)))
                        .expect("Failed to send logs to channel"),
                    Err(err) => println!("Err encoding JSON: {}", err),
                },

                Err(err) => println!("Error converting FalconLog: {}", err),
            }

            if envelope[0] == "FATAL_SIGNAL" {
                break;
            }
        }

        if poll_items[1].is_readable() {
            event.recv(&mut msg, 0).expect("failed to recieve message");
            let bytes: Vec<u8> = (*msg).to_vec();

            let events: Vec<FalconSignal> = bytes
                .chunks_exact(std::mem::size_of::<FalconSignal>())
                .map(FalconSignal::from)
                .collect();
            eprintln!("Received {} events", events.len());
            match serde_json::to_string(&FalconMessage::Events(downsample(10, events))) {
                Ok(json) => channel
                    .send(Ok(warp::ws::Message::text(json)))
                    .expect("Failed to send events to channel"),
                Err(err) => println!("Error encoding JSON: {}", err),
            }
        }
    }
}

async fn user_connected(ws: warp::ws::WebSocket) {
    println!("Connected WebSocket");
    let (ws_tx, _) = ws.split();

    let (tx, rx) = mpsc::unbounded_channel();
    tokio::task::spawn_blocking(|| {
        falcon_event_handler(tx);
    });

    tokio::task::spawn(rx.forward(ws_tx));
}

#[tokio::main]
async fn main() {
    let bridge_route = warp::path("bridge")
        .and(warp::ws())
        .map(|ws: warp::ws::Ws| {
            ws.on_upgrade(move |websocket: warp::ws::WebSocket| user_connected(websocket))
        });

    println!("Serving...");
    warp::serve(bridge_route).run(([127, 0, 0, 1], 7778)).await;
}
