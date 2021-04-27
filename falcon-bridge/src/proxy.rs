use std::collections::HashSet;
use std::sync;

use futures::StreamExt;
use log::{debug, error};
use tokio::sync::mpsc;
use tokio::sync::{broadcast, RwLock};
use tokio::task;
use tokio::time::Duration;
use tokio_stream::wrappers::{ReceiverStream, UnboundedReceiverStream};
use uuid::Uuid;

use crate::falcon;
use crate::model;

const CHANNEL_SIZE: usize = 1000;

pub struct Proxy {
    bcast: broadcast::Sender<model::OutputParcel>,
    clients: RwLock<HashSet<Uuid>>,
    falcon_client: sync::Arc<sync::RwLock<falcon::FalconClient>>,
}

impl Proxy {
    pub fn new() -> Self {
        let (bcast, _) = broadcast::channel::<model::OutputParcel>(CHANNEL_SIZE);

        let falcon_client: sync::Arc<sync::RwLock<falcon::FalconClient>> =
            sync::Arc::new(sync::RwLock::new(falcon::FalconClient::new()));

        Proxy {
            bcast,
            clients: Default::default(),
            falcon_client,
        }
    }

    pub async fn subscribe(&self, id: Uuid) -> broadcast::Receiver<model::OutputParcel> {
        self.clients.write().await.insert(id);
        self.bcast.subscribe()
    }

    pub async fn send(&self, message: model::ProxyMessage) {
        if self.bcast.receiver_count() == 0 {
            return;
        }
        self.clients.read().await.iter().for_each(|user_id| {
            self.bcast
                .send(model::OutputParcel::new(*user_id, message.clone()))
                .unwrap();
        });
    }

    pub fn send_targeted(&self, client_id: Uuid, message: model::ProxyMessage) {
        if self.bcast.receiver_count() > 0 {
            self.bcast
                .send(model::OutputParcel::new(client_id, message))
                .unwrap();
        }
    }

    pub async fn on_disconnect(&self, client_id: Uuid) {
        self.clients.write().await.remove(&client_id);
    }

    pub async fn run(&self, receiver: mpsc::UnboundedReceiver<model::InputParcel>) {
        let (falcon_response_tx, proxy_response_rx) =
            mpsc::channel::<falcon::FalconResponse>(CHANNEL_SIZE);
        let (proxy_request_tx, falcon_request_rx) =
            mpsc::channel::<falcon::FalconRequest>(CHANNEL_SIZE);
        let (event_tx, event_rx) = mpsc::channel::<model::ProxyMessage>(CHANNEL_SIZE);

        let falcon_client_requests = self.falcon_client.clone();

        let falcon_client_events = self.falcon_client.clone();

        task::spawn_blocking(move || {
            falcon::requests(
                falcon_client_requests,
                falcon_response_tx,
                falcon_request_rx,
            );
        });

        task::spawn_blocking(move || {
            falcon::subscribe(falcon_client_events, event_tx);
        });

        let process_requests = UnboundedReceiverStream::new(receiver)
            .for_each(|request| self.process(request, &proxy_request_tx));

        let fwd_responses = ReceiverStream::new(proxy_response_rx)
            .map(|response| model::ProxyMessage::Response(response.data))
            .for_each(|parcel| async {
                self.send(parcel).await;
            });

        let fwd_events = ReceiverStream::new(event_rx).for_each(|evt| self.send(evt));

        tokio::select! {
            _ = process_requests => {},
            _ = fwd_responses => {},
            _ = fwd_events => {},
        }
    }

    pub async fn terminate(&self) {
        debug!("Trying to terminate Falcon connections");
        if let Ok(mut client) = self.falcon_client.write() {
            client.terminate();
            debug!("Terminated Falcon connections");
        } else {
            error!("Could not acquire lock on client");
        }
    }

    async fn process(
        &self,
        request: model::InputParcel,
        proxy_request_tx: &mpsc::Sender<falcon::FalconRequest>,
    ) {
        match request.input {
            model::ClientRequest::Ping => {
                self.send_targeted(request.client_id, model::ProxyMessage::Pong)
            }
            model::ClientRequest::Control(ctrl) => self.process_control(&ctrl).await,
            model::ClientRequest::Falcon(req) => {
                if let Err(err) = proxy_request_tx
                    .send_timeout(
                        falcon::FalconRequest {
                            from: request.client_id,
                            data: req,
                        },
                        Duration::from_millis(100),
                    )
                    .await
                {
                    error!("Error forwarding request to Falcon: #{:?}", err);
                }
            }
        }
    }

    async fn process_control(&self, control: &model::ProxyControl) {
        let result: Vec<String> = match control {
            model::ProxyControl::Connect(addr) => {
                self.falcon_client.write().unwrap().connect(&addr);
                vec![String::from("connected"), addr.to_string()]
            }
            model::ProxyControl::Disconnect => {
                self.falcon_client.write().unwrap().disconnect();
                vec![String::from("disconnected")]
            }
            model::ProxyControl::Terminate => {
                self.falcon_client.write().unwrap().terminate();
                vec![String::from("terminated")]
            }
        };

        self.send(model::ProxyMessage::Ack(result)).await;
    }
}
