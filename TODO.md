# TODO Items

## Alpha 1

- [x] launch client by running a single program (./falcon-client; or double-clicking an icon)
- [x] Interactive connection/disconnection/reconnection to/from a running Falcon server instance
    - [x] Bridge should not automatically try to connect to Falcon
- [ ] Load a YAML graph from Falcon and editing options
    - [x] Correctly parse the YAML
    - [x] Send the Graph to the server (["graph", "build", <YAML>])
    - [x] Parse options from the server
    - [ ] Display options UI
- [x] Start and stop graph processing using the loaded graph
- [ ] Scrolling and zooming the main plot

## Later

* Selecting an area within the main plot to display in a "zoomed" fixed plot
* Receive and plot multiple data streams
* Query the server for available graph resources ("resource list" command) [DONE]
* Send a graph to the server ("graph build" command) [DONE]
* Track the state of the server (maybe an FSA?)
* Get Falcon server-side graph definition ("graph yaml" command) [DONE]
* Get node parameter details (don't know the command)
* User interaction flow for loading a graph: display server-side resources -> display client side file picker [DONE]
* Load selected graph into server -> request processed graph -> parse YAML client side -> request node parameters from server -> display graph

## MEETING
* Debug graph sent to Falcon [DONE]
* Run test setup with generated ripple events [got new files]
* Find out how to get and set options []
* Check that you're getting logging and event data [DONE]
