mod client;
mod error;
mod falcon;
mod model;
mod proxy;
mod server;

// TODO: Have a look at https://outcrawl.com/rust-react-realtime-chat
// also: https://github.com/tinrab/rusty-chat
#[tokio::main]
async fn main() {
    env_logger::init();
    // let bridge = warp::path("bridge")
    //     .and(warp::ws())
    //     .map(|ws: warp::ws::Ws| {
    //         ws.on_upgrade(move |websocket: warp::ws::WebSocket| user_connected(websocket))
    //     });

    // let cors = warp::cors()
    //     .allow_origin("http://localhost:1234")
    //     .allow_origin("http://localhost:8000")
    //     .allow_methods(vec!["GET"]);

    // let index = warp::path::end()
    //     // Just respond with 200 OK (TODO: eventually serve the web app. See: https://doc.rust-lang.org/std/macro.include_str.html)
    //     .map(warp::reply)
    //     .with(cors);

    // let routes = index.or(bridge);

    // println!("Serving...");
    // warp::serve(routes).run(([127, 0, 0, 1], 7778)).await;

    let server = server::Server::new(7778);
    server.run().await;
}
