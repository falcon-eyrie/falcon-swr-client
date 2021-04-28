#![warn(missing_docs)]
//! This module defines shared data structures.

use std::convert::TryFrom;

use chrono::NaiveDateTime;
use serde::{Deserialize, Serialize};
use uuid::Uuid;

/// Ripple event data from Falcon.
#[derive(Debug, Serialize, Clone, Default)]
#[repr(C)]
pub struct FalconSignal {
    /// Offset in microseconds since the beginning of the experiment.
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

/// Downsample the number of events sent by Falcon.
///
/// Falcon can send a very large number of events, more than can be displayed on
/// individual pixels on a hipdi display. To improve performance the downsampling happens here before
/// events are sent to the browser.
///
/// This is simple Min/Max downsampling. The data is split into `buckets` chunks of roughly equal
/// size. Within each chunk the minimum and maximum `signal` values for each [FalconSignal] are found.
/// These minimum and maximum `signal` values are then reconstructed into `timestamp` order.
/// There should be 2 * `buckets` [FalconSignal] values in the resulting output.
///
/// # Examples
/// ```
/// let input = vec![FalconSignal{timestamp: 0, signal: 5, threshold: 0},
///                  FalconSignal{timestamp: 1, signal: 10, threshold: 0},
///                  FalconSignal{timestamp: 2, signal: 0, threshold: 0}
///                 ];
/// let expected = vec![FalconSignal{timestamp: 1, signal: 10, threshold: 0},
///                     FalconSignal{timestamp: 2, signal: 0, threshold: 0}
///                     ];
/// assert!(downsample(1, input) == expected);
/// ```
pub fn downsample(buckets: usize, events: Vec<FalconSignal>) -> Vec<FalconSignal> {
    let chunk_size = events.len() / buckets;
    let mut downsampled: Vec<FalconSignal> = events
        .as_slice()
        .chunks(chunk_size)
        .flat_map(|chunk| {
            vec![
                chunk
                    .iter()
                    .max_by(|x, y| x.signal.partial_cmp(&y.signal).unwrap())
                    .unwrap_or(&Default::default())
                    .clone(),
                chunk
                    .iter()
                    .min_by(|x, y| x.signal.partial_cmp(&y.signal).unwrap())
                    .unwrap_or(&Default::default())
                    .clone(),
            ]
        })
        .collect();

    downsampled.sort_unstable_by(|a, b| a.timestamp.cmp(&b.timestamp));
    downsampled
}

/// A Falcon log message.
#[derive(Debug, Clone, Serialize)]
pub struct FalconLog {
    /// The log level.
    level: String,

    /// A unix microsecond timestamp.
    timestamp: i64,

    /// The log message.
    message: String,
}

impl TryFrom<&Vec<String>> for FalconLog {
    type Error = String;

    fn try_from(data: &Vec<String>) -> Result<Self, Self::Error> {
        match NaiveDateTime::parse_from_str(data[1].as_str(), "%Y/%m/%d %H:%M:%S %f") {
            Ok(datetime) => Ok(FalconLog {
                level: data[0].clone(),
                timestamp: datetime.timestamp() * 1000,
                // Fatal level messages don't have a message field.
                message: data.get(2).unwrap_or(&String::from("")).to_string(),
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

/// Messages that are not intended to be forwarded to Falcon but
/// are used to control the behaviour of this proxy application.
#[derive(Debug, Clone, Deserialize)]
#[serde(tag = "method", content = "args")]
pub enum ProxyControl {
    /// Connect to a falcon server with this address.
    #[serde(rename = "connect")]
    Connect(String),

    /// Disconnect from a Falcon server.
    #[serde(rename = "disconnect")]
    Disconnect,

    /// Kill the proxy process.
    #[serde(rename = "terminate")]
    Terminate,
}

/// Represents the structure of a message from a connected Client. All
/// client messages muct follow this structure.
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

/// Respresents the structure of messages sent to a connected Client.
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

/// Wraps a message from the Server to the Proxy.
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

/// Wraps a message from the Proxy to the Server.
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
