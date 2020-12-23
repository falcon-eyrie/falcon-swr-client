# TODO Items

## Alpha 1

- [ ] launch client by running a single program (./falcon-client; or double-clicking an icon)
- [ ] Interactive connection/disconnection/reconnection to/from a running Falcon server instance
    - [ ] Bridge should not automatically try to connect to Falcon
- [ ] Load a YAML graph from Falcon and editing options
    - [x] Correctly parse the YAML
    - [-] Send the Graph to the server
    - [ ] Parse options from the server
    - [ ] Display options UI
- [ ] Start and stop graph processing using the loaded graph
- [ ] Scrolling and zooming the main plot

## Later

* Selecting an area within the main plot to display in a "zoomed" fixed plot
* Receive and plot multiple data streams
* Query the server for available graph resources ("resource list" command)
* Send a graph to the server ("graph build" command)
* Track the state of the server (maybe an FSA?)
* Get serve-side graph definition ("graph yaml" command)
* Get node parameter details (don't know the command)
* User interaction flow for loading a graph: display server-side resources -> display client side file picker
* Load selected graph into server -> request processed graph -> parse YAML client side -> request node parameters from server -> display graph
