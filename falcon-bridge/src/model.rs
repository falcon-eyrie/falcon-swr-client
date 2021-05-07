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
    Disconnect(String),

    /// Kill the proxy process.
    #[serde(rename = "terminate")]
    Terminate,

    /// Request the Bridge version string
    #[serde(rename = "version")]
    Version,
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
    /// Response to a ping message
    #[serde(rename = "pong")]
    Pong,

    /// Log messages from Falcon
    #[serde(rename = "log")]
    Log(FalconLog),

    /// Event messages from Falcon
    #[serde(rename = "events")]
    Events(FalconEvents),

    /// Response from Falcon to a client request
    #[serde(rename = "response")]
    Response(Vec<Vec<String>>),

    /// Bridge acknowledgement of a client request
    #[serde(rename = "ack")]
    Ack(Vec<String>),

    /// Bridge error
    #[serde(rename = "error")]
    Error(String),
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
