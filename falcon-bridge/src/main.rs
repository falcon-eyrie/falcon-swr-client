use futures::{FutureExt, StreamExt};
use std::convert::From;
use warp::Filter;

const LOG_PORT: i32 = 5556;
const EVENT_PORT: i32 = 7777;

#[derive(Debug)]
#[repr(C)]
struct FalconSignal {
    timestamp: u64,
    sig: f64,
    nal: f64,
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
            sig: f64::from_le_bytes(sig),
            nal: f64::from_le_bytes(nal),
        }
    }
}

fn zeromq_handler() {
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

            println!("kind: {}", envelope[0]);
            println!("timestamp: {}", envelope[1]);
            if envelope.len() == 3 {
                println!("message: {}", envelope[2]);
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
        }
    }
}

#[tokio::main]
async fn main() {
    let bridge_route = warp::path("bridge")
        .and(warp::ws())
        .map(|ws: warp::ws::Ws| {
            ws.on_upgrade(|websocket: warp::filters::ws::WebSocket| {
                println!("Connected WS");
                let (ws_tx, ws_rx) = websocket.split();
                ws_rx.forward(ws_tx).map(|result| {
                    if let Err(e) = result {
                        eprintln!("websocket error: {:?}", e);
                    }
                })
            })
        });

    let ws = warp::serve(bridge_route).run(([127, 0, 0, 1], 7778));

    let zmq = tokio::task::spawn_blocking(|| {
        zeromq_handler();
    });

    tokio::join!(ws, zmq);
}
