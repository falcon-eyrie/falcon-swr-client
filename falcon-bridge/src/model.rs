#![warn(missing_docs)]
//! This module defines shared data structures.

use std::convert::TryFrom;

use chrono::NaiveDateTime;
use serde::{Deserialize, Serialize};
use uuid::Uuid;
extern crate flatbuffers;
 
#[allow(dead_code, unused_imports)]
#[path = "datatype_generated.rs"]
mod datatype_generated;
pub use datatype_generated::RootMsg; 
pub use datatype_generated::DataType;
/// Ripple event data from Falcon.
#[derive(Debug, Serialize, Clone, Default)]
#[repr(C)]
pub struct FalconSeries {
    timestamp: u64,
    target: String,
    signal: Vec<f64>,
}

/// Ripple event data from Falcon.
#[derive(Debug, Serialize, Clone, Default)]
#[repr(C)]
pub struct FalconTTLEvent {
    timestamp: u64,
    target: String,
    name: String,
}

#[derive(Debug, Serialize, Clone)]
#[repr(C)]
#[serde(tag = "subcategory", content = "subdata")]
pub enum FalconSignal {
   #[serde(rename = "events")]
   Event(FalconTTLEvent),
    #[serde(rename = "series")]
   Series(FalconSeries),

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

impl From<&[u8]> for FalconEvents{
    fn from(bytes: &[u8]) -> Self {
    
    
        // Insert here flatbuffers deserialization
        let data =  datatype_generated::root_as_root_msg(*&bytes).expect("Unable to read the buffer");
        let channel = data.channels().unwrap().get(0);
        
        let events = match channel.data_type() {
             datatype_generated::DataType::Float64Series => {
                
                let sign = channel.data_as_float_64series().unwrap().array().unwrap();
                let ts = channel.data_as_float_64series().unwrap().time().unwrap();
                let shape = channel.data_as_float_64series().unwrap().shape().unwrap();
                println!("Received {} events.", shape.get(0));
                let mut n = 0;
                let mut ev:Vec<FalconSignal> = Vec::new();
                
                
                while n < ts.len() { 
                   let mut s: Vec<f64> = Vec::new();
                   
                   for i in 0..=shape.get(1){
                    s.push(sign.get(n+ usize::try_from(i).unwrap()));
                   }
                   
                    ev.push(FalconSignal::Series(
                        FalconSeries {
                        timestamp: ts.get(n),
                        signal: s,
                        target: String::from("hippocampus"),
                        // Add different info type from the new format
                    }));
                    n=n+ usize::try_from(shape.get(1)).unwrap();
               }
               ev
            },
            datatype_generated::DataType::Float64Value => {
                
                let sign = channel.data_as_float_64value().unwrap().value();
                let ts = channel.data_as_float_64value().unwrap().time();
                println!("Received 1 events.");

                let mut ev:Vec<FalconSignal> = Vec::new();
                ev.push(FalconSignal::Series(
                        FalconSeries {
                            timestamp: ts,
                            signal: [sign].to_vec(),
                            target: String::from("hippocampus"),
                    }));
               ev
            },
            
            datatype_generated::DataType::Float32Value => {
                
                let sign = channel.data_as_float_64value().unwrap().value();
                let ts = channel.data_as_float_64value().unwrap().time();
                println!("Received 1 events.");

                let mut ev:Vec<FalconSignal> = Vec::new();
                ev.push(FalconSignal::Series(
                      FalconSeries {
                        timestamp: ts,
                        signal: [sign as f64].to_vec(),
                        target: String::from("hippocampus"),
                    }));
               ev
            },
            datatype_generated::DataType::Float32Series => {
                
                let sign = channel.data_as_float_64series().unwrap().array().unwrap();
                let ts = channel.data_as_float_64series().unwrap().time().unwrap();
                let shape = channel.data_as_float_64series().unwrap().shape().unwrap();
                println!("Received {} events.", shape.get(0));
                let mut n = 0;
                let mut ev:Vec<FalconSignal> = Vec::new();
                
                
                while n < ts.len() { 
                   let mut s: Vec<f64> = Vec::new();
                   
                   for i in 0..=shape.get(1){
                    s.push(sign.get(n+ usize::try_from(i).unwrap()) as f64);
                   }
                   
                    ev.push(FalconSignal::Series(
                       FalconSeries {
                        timestamp: ts.get(n),
                        signal: s,
                        target: String::from("hippocampus"),
                    }));
                    n=n+ usize::try_from(shape.get(1)).unwrap();
               }
               ev
            },
            datatype_generated::DataType::StringValue => {
                let name = channel.data_as_string_value().unwrap().value().unwrap();
                let ts = channel.data_as_string_value().unwrap().time();
                let mut ev:Vec<FalconSignal> = Vec::new();
                ev.push(FalconSignal::Event(FalconTTLEvent {
                        timestamp: ts,
                        name: name.to_string(),
                        target: String::from("hippocampus"),
                        // Add different info type from the new format
                    }));
               ev
                
            }
            
            
            _ => {panic!("Not yet implemented");},
            
        };
        
        FalconEvents {
        target:  String::from("main"),
        events: events,
        }
      
        
    }
    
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
