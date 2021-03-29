use std::convert::TryFrom;

use chrono::NaiveDateTime;
use serde::{Deserialize, Serialize};
use uuid::Uuid;

#[derive(Debug, Serialize, Clone, Default)]
#[repr(C)]
pub struct FalconSignal {
    timestamp: u64,
    signal: f64,
    threshold: f64,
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

pub fn downsample(buckets: usize, events: Vec<FalconSignal>) -> Vec<FalconSignal> {
    let chunk_size = events.len() / buckets;
    let mut downsampled: Vec<FalconSignal> = events
        .as_slice()
        .chunks(chunk_size)
        .flat_map(|chunk| {
            vec![
                chunk
                    .iter()
                    .max_by(|x, y| {
                        x.signal.partial_cmp(&y.signal).expect(
                            format!("No ordering between {} and {}", x.signal, y.signal).as_str(),
                        )
                    })
                    .unwrap_or(&Default::default())
                    .clone(),
                chunk
                    .iter()
                    .min_by(|x, y| {
                        x.signal.partial_cmp(&y.signal).expect(
                            format!("No ordering between {} and {}", x.signal, y.signal).as_str(),
                        )
                    })
                    .unwrap_or(&Default::default())
                    .clone(),
            ]
        })
        .collect();

    downsampled.sort_unstable_by(|a, b| a.timestamp.cmp(&b.timestamp));
    downsampled
}

#[derive(Debug, Clone, Serialize)]
pub struct FalconLog {
    level: String,
    timestamp: i64,
    message: String,
}

impl TryFrom<&Vec<String>> for FalconLog {
    type Error = String;

    fn try_from(data: &Vec<String>) -> Result<Self, Self::Error> {
        match NaiveDateTime::parse_from_str(data[1].as_str(), "%Y/%m/%d %H:%M:%S %f") {
            Ok(datetime) => Ok(FalconLog {
                level: data[0].clone(),
                timestamp: datetime.timestamp() * 1000,
                message: data[2].clone(),
            }),

            Err(err) => Err(format!("Cannot parse timestamp {}: {}", data[1], err)),
        }
    }
}

/// Represents a collected series of events from the
/// Falcon server.
#[derive(Debug, Clone, Serialize)]
pub struct FalconEvents {
    /// The client supplied name for where these events
    /// should be directed.
    pub target: String,

    /// The collection of events.
    pub events: Vec<FalconSignal>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(tag = "method", content = "args")]
pub enum ProxyControl {
    #[serde(rename = "connect")]
    Connect(String),

    #[serde(rename = "disconnect")]
    Disconnect,

    #[serde(rename = "terminate")]
    Terminate,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(tag = "category", content = "args")]
pub enum ClientRequest {
    #[serde(rename = "control")]
    Control(ProxyControl),

    #[serde(rename = "falcon")]
    Falcon(Vec<String>),

    #[serde(rename = "ping")]
    Ping,
}

#[derive(Debug, Clone, Serialize)]
#[serde(tag = "category", content = "data")]
pub enum ProxyMessage {
    #[serde(rename = "pong")]
    Pong,

    #[serde(rename = "log")]
    Log(FalconLog),

    #[serde(rename = "events")]
    Events(FalconEvents),

    #[serde(rename = "response")]
    Response(Vec<Vec<String>>),

    #[serde(rename = "ack")]
    Ack(Vec<String>),
}

#[derive(Debug, Clone)]
pub struct InputParcel {
    pub client_id: Uuid,
    pub input: ClientRequest,
}

impl InputParcel {
    pub fn new(client_id: Uuid, input: ClientRequest) -> Self {
        InputParcel { client_id, input }
    }
}

#[derive(Debug, Clone)]
pub struct OutputParcel {
    pub client_id: Uuid,
    pub output: ProxyMessage,
}

impl OutputParcel {
    pub fn new(client_id: Uuid, output: ProxyMessage) -> Self {
        OutputParcel { client_id, output }
    }
}
