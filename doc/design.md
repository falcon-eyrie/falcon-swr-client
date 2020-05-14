# Falcon UI Design Document
***

## Context
The Falcon server software ([source](),
[publication](http://iopscience.iop.org/article/10.1088/1741-2552/aa7526)) is connected
to sensor hardware as part of an experimental setup.
The server is expected to run on the same local network (if not the same machine) as the
GUI. The GUI has a ZeroMQ TCP pub/sub connection with the server. It is concievable that
multiple different GUI implementations tailored to different purposes could exist in the future.

![Falcon GUI client context](images/context.png)

The Falcon server executes a "graph" with outputs to files or 0MQ.

## Goals
* Display real-time sensor data (and overlay ripple evnts)
* Edit Falcon graphs (including in textual/yaml format - with syntax highlighting).
* Display messages from Falcon
* Tweak ripple detection parameters

## Non-Goals

## Milestones
* UI library presenting an API covering all requirements
* 1st GUI prototype for ripple detection
* 2nd GUI prototype for visual graph programming

## Functional Requirements

1. Display real-time plot of sensor data and overlay of ripple events.
    * The user may wish to see log messages on the same screen.
    * The user may wish to adjust graph parameters on the same screen.
1. Plot of events should have limited time-travel (back in time)
    * This could be a horizontal scroll and/or zoom.
1. User should be able to see log messages (log-level should be colour coded)
1. User should be able to adjust these parameters:
    * detection threshold (Ranging from x to y inclusive)
    * toggle output triggers
    * ...?
1. Provide a graphical interface for creating a "real-time processing graph"
    * See [documentation](/#)


## Non-functional Requirements

### Availability
* Open source. Select copyright license?
* Publish on software package indexes
* Publish in a Journal article?

### Performance

### Security

### Quality
* Documentation
* Tests
* Ongoing maintenance

## Constraints

1. Must run on a reasonable laptop computer running one of these environments:
    * Windows 10
    * GNU/Linux

1. Must be able to interface with these technologies:
    * ZeroMQ
    * YAML

## Existing solution
![Current Falcon ripple-detection client](images/current_falcon_client_main.png)

![Current Falcon client plot](images/current_falcon_client_plot.png)

## Proposed Design

## Alternative Designs

1. JVM/Python based UI library with 0MQ connection to the server publishes an HTTP API.
   Web-browser client connects to the UI library and interacts with HTTP.
   
1. JVM/Python based UI library with 0MQ connection to the server. Used as a library for a native GUI
   application.

## Open Questions
1. What level of knowledge do you expect the user to have?
1. Is the Falcon server ZeroMQ API documented?
1. Falcon does the ripple event detection? What is published?
1. What is the range of detection thresholds?
1. Is the real-time processing graph documented? Examples?
1. Should the ripple detection app be based on the existing "...sepatate Python application that plots the processed data stream..."?
1. Falcon server test data/environment? Access to a test environment?
1. What types of plot do you expect to need/want?
1. Do you have any static analysis for YAML graphs? Library/ZMQ endpoint to parse the graph?
1. "... standard (text) file that describes the properties and capabilities [of nodes]". Does this exist? Do you want me to define such a format (if so it should be integrated into the server as well)?
1. What does "manually loading a graph into Falcon" look like?
1. What are "output triggers"? Are they discoverable?
1. The UI design from Lucasz: is it useful? Do you like it? Comments?
1. The UI design from Lucasz has "STOP" and "START" buttons. Is there a requirement for recording (events, data stream)? Might the user want to pause the event stream?
1. How do you envision a user starting this GUI? e.g. double-clicking an icon on the desktop / visit a web address / type at the command line. Would they need to know the server address?
1. Would it be useful for the GUI to be accessible over the internet?
1. What limitations does the current plotting application have?
1. How can the design/prototype/final solution be evaluated? When is it complete?
1. Whats the best way to contact you for quick answers to questions that might come up?
1. What's the most important feature?
