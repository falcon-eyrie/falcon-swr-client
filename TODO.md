# TODO Items

## Proof of concept [Demo 3-Aug-2020]

- [x] Display ripple plot data
- [x] Basic web UI

## Alpha 1 [Demo 15-Apr-2021]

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

## Alpha 2 (22-Apr)
- [ ] Release build does not display the client
- [ ] Graph view resizing is unreliable
- [ ] Better error handling in the bridge (lock up when falcon crashes, no abort(),)
- [ ] Make the log messages more pretty and filterable
- [ ] Refresh view on plot deletes all data. This should be another button.
- [ ] Real-time scroll on the plot breaks when user pans plot.
- [ ] MINOR: Make the resources list prettier (keep only graph:// is fine)
- [ ] Developer documentation
  - How to build with and without docker
  - Module programmers documentation

## Beta 1 (6-May)
- [ ] Modify static options before building the graph (rebuild when user clicks START)
- [ ] Graph nodes should have a "collapse" button that displays only node name/type and expands
      to a scrollable list of all options.
- [ ] Design the streaming data format to be more flexible and adapt client.
  - (time since exp start, signal, thresh)
  - (abs timestamp, ...)
  - (debug info, ...)
  - (timestamp, ripple detection ignored | filtered | ... )

### Discussion on data stream protocol
A (0): (time since exp start, signal, thresh)
B (1) : (abs timestamp, ...)
C (2):( debug info, ...)
D (3): (timestamp, ripple detection ignored | filtered | ... )

AAAAAAA B AAAAA BBB AAAAA

[HEADER: (type+size)| [i1], [i2], ...]

struct formatA {
   packet_interpretation_byte (pib): u8, 0
   timestamp: u64,
   signal: f32,
   threshold: f32,
}

struct formatB {
   packet_interpretation_byte (pib): u8,1
   timestamp: u64,
   data: u32,
}

struct formatC {
   packet_interpretation_byte (pib): u8, 2
   processor: [char; 10],
   data: f32,
}

[structA, structA, structB, structA, structC, ...]


[{pib: 1, timestamp: 398547645, data: 3958763}, {pib: 0, ts: 93857q23, s: 394587, t: 43659435867}...]

## Beta 2 (1-Jun)
- [ ] Add in interactive markers for (filterd | dropped | stimulation) events that can be clicked and zoomed. Maybe in a
      seperate plot. These markers should be filterable.
- [ ] Display counters for filterd | dropped | stimulation events. Can these be saved (as a file).
- [ ] JOSS draft paper.

## Nice to have
- [ ] Windows build of the client








