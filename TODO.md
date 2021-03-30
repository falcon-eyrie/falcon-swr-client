# TODO Items

## Alpha 1

- [x] launch client by running a single program (./falcon-client; or double-clicking an icon)
- [x] Interactive connection/disconnection/reconnection to/from a running Falcon server instance
    - [x] Bridge should not automatically try to connect to Falcon
- [x] Load a YAML graph from Falcon and editing options
    - [x] Correctly parse the YAML
    - [x] Send the Graph to the server (["graph", "build", <YAML>])
    - [x] Parse options from the server
    - [x] Display options UI
- [x] Start and stop graph processing using the loaded graph
- [x] Scrolling and zooming the main plot
- [x] Add "save" button to the graph display
- [x] Add "reset view" button to the graph display
- [x] Make text in graph nodes invisible to mouse events
- [x] Change graph node background colour to something less alarming
- [ ] Windows build of the client
- [ ] Better error handling in the bridge
- [ ] Graph node options should be collapsible (especially since rendering across browsers is very bad!)
- [ ] Colour scheme (check: https://www.schemecolor.com/color/web)
- [ ] Make the log messages more pretty and filterable
- [ ] Make the resources list prettier


## Later

* Selecting an area within the main plot to display in a "zoomed" fixed plot
* Receive and plot multiple data streams








