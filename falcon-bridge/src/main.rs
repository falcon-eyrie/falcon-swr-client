mod client;
mod error;
mod falcon;
mod model;
mod proxy;
mod server;

use log::error as log_error;
use tokio::time;
use webbrowser;

#[tokio::main]
async fn main() {
    env_logger::init();
    let server = server::Server::new(7778);

    tokio::spawn(async {
        time::sleep(time::Duration::from_secs(1)).await;
        match webbrowser::open("http://localhost:7778/") {
            Err(err) => log_error!("Unable to launch browser: {}", err),
            Ok(_) => (),
        }
    });

    server.run().await;
}
