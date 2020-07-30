use chrono::NaiveDateTime;
use futures::StreamExt;
use serde::Serialize;
use std::convert::From;
use std::convert::TryFrom;
use tokio::sync::mpsc;
use warp::Filter;

const REQUEST_PORT: i32 = 5555;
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
    Response(Vec<Vec<String>>),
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
                timestamp: datetime.timestamp() * 1000,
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

fn extract_request(msg: warp::ws::Message) -> serde_json::Result<Vec<String>> {
    match msg.to_str() {
        Ok(json_text) => {
            let value: Vec<String> = serde_json::from_str(json_text)?;
            Ok(value)
        }
        _ => Err(serde::ser::Error::custom("Error extracting message")),
    }
}

fn falcon_event_handler(
    send: mpsc::UnboundedSender<Result<warp::ws::Message, warp::Error>>,
    mut recv: mpsc::UnboundedReceiver<Result<warp::ws::Message, warp::Error>>,
) {
    println!("In 0mq event handler");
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

    let requests = ctx.socket(zmq::REQ).unwrap();
    requests
        .connect(format!("tcp://localhost:{}", REQUEST_PORT).as_str())
        .expect("failed to connect to requests");

    println!("Waiting for messages...");
    let mut poll_items = [
        logger.as_poll_item(zmq::POLLIN),
        event.as_poll_item(zmq::POLLIN),
        requests.as_poll_item(zmq::POLLIN),
    ];

    let mut requested: Option<Vec<String>> = None;
    let mut msg = zmq::Message::new();
    loop {
        if requested.is_none() {
            match recv.try_recv() {
                Ok(Ok(client_data)) => match extract_request(client_data) {
                    Ok(text) => {
                        requests
                            .send_multipart(text.iter(), 0)
                            .expect("Failed sending request");
                        requested = Some(text);
                    }

                    _ => eprintln!("Error"),
                },
                _ => (),
            };
        }

        zmq::poll(&mut poll_items, 50).unwrap();

        if poll_items[0].is_readable() {
            let envelope: Vec<String> = logger
                .recv_multipart(0)
                .expect("failed receiving multi-part message")
                .into_iter()
                .map(|part| String::from_utf8(part).unwrap())
                .collect();

            match FalconLog::try_from(&envelope) {
                Ok(msg) => match serde_json::to_string(&FalconMessage::Log(msg)) {
                    Ok(json) => send
                        .send(Ok(warp::ws::Message::text(json)))
                        .expect("Failed to send logs to channel"),
                    Err(err) => println!("Err encoding JSON: {}", err),
                },

                Err(err) => println!("Error converting FalconLog: {}", err),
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
                Ok(json) => send
                    .send(Ok(warp::ws::Message::text(json)))
                    .expect("Failed to send events to channel"),
                Err(err) => println!("Error encoding JSON: {}", err),
            }
        }

        if poll_items[2].is_readable() {
            let envelope: Vec<Vec<String>> = match requested {
                Some(request) => vec![
                    request,
                    requests
                        .recv_multipart(0)
                        .expect("failed receiving multi-part message")
                        .into_iter()
                        .map(|part| String::from_utf8(part).unwrap())
                        .collect(),
                ],
                None => vec![vec![], vec![]],
            };

            match serde_json::to_string(&FalconMessage::Response(envelope)) {
                Ok(json) => send
                    .send(Ok(warp::ws::Message::text(json)))
                    .expect("Failed to fwd response"),
                Err(err) => eprintln!("Err encoding JSON: {}", err),
            }

            requested = None;
        }
    }
}

async fn user_connected(ws: warp::ws::WebSocket) {
    println!("Connected WebSocket");
    let (ws_tx, mut ws_rx) = ws.split();

    let (request_tx, request_rx) = mpsc::unbounded_channel();
    let (event_tx, event_rx) = mpsc::unbounded_channel();
    tokio::task::spawn_blocking(|| {
        falcon_event_handler(event_tx, request_rx);
    });

    tokio::task::spawn(event_rx.forward(ws_tx));

    while let Some(result) = ws_rx.next().await {
        let msg = match result {
            Ok(msg) => msg,
            Err(e) => {
                eprintln!("websocket error: {}", e);
                break;
            }
        };
        match msg.to_str() {
            Ok(text) => {
                request_tx
                    .send(Ok(warp::ws::Message::text(text)))
                    .expect("Channel send failed");
            }
            Err(_) => {
                println!("Received non-text msg: {:?}", msg);
            }
        };
    }
}

#[tokio::main]
async fn main() {
    let bridge = warp::path("bridge")
        .and(warp::ws())
        .map(|ws: warp::ws::Ws| {
            ws.on_upgrade(move |websocket: warp::ws::WebSocket| user_connected(websocket))
        });

    let cors = warp::cors()
        .allow_origin("http://localhost:8000")
        .allow_methods(vec!["GET"]);

    let index = warp::path::end()
        .map(warp::reply) //Just respond with 200 OK
        .with(cors);

    let routes = index.or(bridge);

    println!("Serving...");
    warp::serve(routes).run(([127, 0, 0, 1], 7778)).await;
}
