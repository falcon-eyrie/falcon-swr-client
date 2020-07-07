# Falcon UI Design Document
***

## Context
The Falcon server software ([source](),
[publication](http://iopscience.iop.org/article/10.1088/1741-2552/aa7526)) is connected
to sensor hardware as part of an experimental setup.
The server is expected to run on the same local network (if not the same machine) as the
GUI. The GUI has a [ZeroMQ](https://zeromq.org/) TCP pub/sub connection with the server. It is concievable that
multiple different GUI implementations tailored to different purposes could exist in the future.

![Falcon GUI client context](images/context.png)

The Falcon server executes a "graph" with outputs to files or ZeroMQ. Above is a diagram displaying
the experimental setup where the falcon server receives sensor data from a single animal and
is running on the same machine as the ripple detection software.

## Goals
* Display real-time sensor data (and overlay ripple evnts)
* Load existing graphs into the Falcon server.
* Display messages from Falcon
* Adjust ripple detection parameters

## Non-Goals
* Will not parse or validate Falcon execution graphs.
* Will not provide a mechanism to create or edit Falcon execution graphs.

## Milestones
* 2020-Aug-1: 1st GUI prototype for ripple detection
* UI library presenting an API covering all requirements

## Functional Requirements

1. Display real-time plot of sensor data and overlay of ripple events.
    * The user may wish to see log messages on the same screen.
    * The user may wish to adjust graph parameters on the same screen.
    * The user may wish to have events over the threshold be marked.
1. Plot of events should have limited time-travel (back in time)
    * This could be a horizontal scroll and/or zoom.
    * This should be filterable.
1. User should be able to see log messages (log-level should be colour coded)
1. User should be able to adjust these parameters:
    * detection threshold for cortex and hippocampus
    * toggle output triggers
    * Smoothing
    * Lockout
    * Detection lockout
1. Parameters should be saved between invokations of the client.

## Non-functional Requirements

### Availability
* Open source: GPLv3+
* Publish on software package indexes

### Performance
* Event display should be as fast as possible (within 1 second).
* Should run on a low spec laptop.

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

## Existing solution
![Current Falcon ripple-detection client](images/current_falcon_client_main.png)

![Current Falcon client plot](images/current_falcon_client_plot.png)

This is a Python app in PyQt that researchers are using daily.

## Proposed Design

## Alternative Designs

1. JVM/Python based UI library with ZeroMQ connection to the server publishes an HTTP API.
   Web-browser client connects to the UI library and interacts with HTTP.
   
1. JVM/Python based UI library with ZeroMQ connection to the server. Used as a library for a native GUI
   application.

## Open Questions
1. What types of plot do you expect to need/want?
1. What limitations does the current plotting application have?
1. How can the design/prototype/final solution be evaluated? When is it complete?
