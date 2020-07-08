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
* Adjust ripple detection parameters based on the execution graph

## Non-Goals
* Will not provide a mechanism to create or edit Falcon execution graphs.

## Milestones
* 2020-Aug-1: 1st GUI prototype for ripple detection
* UI library presenting an API covering all requirements

## Stakeholders
1. Experimenter: a user of this visualisation tool, the person running an experiment.
1. Developer: the person improving and maintaining the software.
1. PI: The Principal Investigator.
1. Manager: Person responsible for overseeing all experiments and software installations.

## Functional Requirements

---
**User story 1**: As an experimenter, I want to be able to see a real-time plot of ripple events that
   breach a threshold that I set. This is so that I can monitor the progress of the experiment,
   notice if there are any problems, and investigate points of interest.

| <a name="f11">F-1-1</a> | Plot window |
|:------------------------|:------------|
| Description | A plot of real-time events  is central to the utility of the application. It should be prominent and easy to return to if the user navigates away. Data displayed in this plot should include individual events and the threshold. x-axis should be time, y-axis should be signal level (in microVolts). |
| References | None |

| <a name="f12">F-1-2</a> | Ripple event markers |
|:------------------------|:---------------------|
| Description | Events that breach the threshold should be marked and "clickable". |
| References | None |

| <a name="f13">F-1-3</a> | Zooming and panning |
|:------------------------|:--------------------|
| Description | The time axis (x-axis) should be zoomable by selecting a region of time that the experimenter wishes to examine. The time axis should also be "draggable" such that data outside the visible region can be examined (panning). |
| References | None |

| <a name="f14">F-1-4</a> | Zoomed plots around ripple events |
|:------------------------|:----------------------------------|
| Description | Clicking on a ripple event marker should display a seperate zoomed plot of the raw data around the event. |
| References | None |

| <a name="f15">F-1-5</a> | Filter events displayed in the plot |
|:------------------------|:------------------------------------|
| Description | The experimenter may wish to dispay markers on all events, only accepted events, only invalid detections, or no markers. |
| References | None |

| <a name="f16">F-1-6</a> | The plot should be no longer than 1 second behind real-time |
|:------------------------|:------------------------------------------------------------|
| Description | It is important that the experimenter be able to observe event in the plot _as they happen_ in real-time. Therefore the delay between event and display should be no longer than 1 second. |
| References | None |

---
**User story 2**: As an experimenter, I want to be able to verify that my experiment is set up correctly and software and connections are functioning as expected. This is so that I can identify and correct any mistakes as early as possible.

| <a name="f21">F-2-1</a> | Display log messages |
|:------------------------|:---------------------|
| Description | Log messages should be indirectly accessible (a single mouse or button press; hidden by default) through a resizable window or panel. Log messages should be highlighted and filterable to draw user attention to what they're looking for.
| References | None |

---
**User story 3**: As an experimenter, I want to be able to "load" a YAML format description of an experiment form the filesystem so that it can be submitted to the Falcon server and so that I can adjust parameters.

| <a name="f31">F-3-1</a> | Load a YAML file from the filesystem |
|:------------------------|:-------------------------------------|
| Description | The user should be able to select a YAML file from the local filesystem |
| References | None |

| <a name="f32">F-3-2</a> | Extract parameters from loaded YAML files |
|:------------------------|:------------------------------------------|
| Description | Loaded YAML files should be parsed to extract adjustable parameters |
| References | None |

| <a name="f33">F-3-3</a> | Submit YAML file to the Falcon server |
|:------------------------|:--------------------------------------|
| Description | "Loading" and "submission" should be two events controlled by the experimenter. Once parameters have been set by the user, they should be able to submit the YAML description to the Falcon server |
| References | None |

---
**User story 4**: As an experimenter, I want to be able to run an experiment with identical parameter values on consecutive animals 

| <a name="f41">F-4-1</a> | Store parameter values for later re-use |
|:------------------------|:----------------------------------------|
| Description | Store user adjusted parameters so that they can be loaded on user request. |
| References | None |


## Non-functional Requirements

### Availability

| <a name="nf1>NF-1</a> | Copyright license |
|:----------------------|:------------------|
| Description | [GPLv3+](https://www.gnu.org/licenses/gpl-3.0.en.html) |
| References | None |

| <a name="nf2">NF-2</a> | Publish on software package indexes |
|:-----------------------|:------------------------------------|
| Description | This software will be published on relevent software ackage indexes |
| References | None |

### Performance

| <a name="nf3">NF-3</a> | Event data received from the Falcon server should be displayable immediately |
|:-----------------------|:-----------------------------------------------------------------------------|
| Description | Event display should be as fast as possible (within 1 second). |
| References | [F-1-6](#f16) |

| <a name="nf4">NF-4</a> | Should run on a low spec tablet computer. |
|:-----------------------|:------------------------------------------|
| Description | Computing resources required to plot real-time data are minimal. This should translate to the ability to run the software on low performance devices such as tablets |
| References | None |

### Quality

| <a name="nf5">NF-5</a> | Documentation |
|:-----------------------|:--------------|
| Description | User documentation should be extensive. Reference material and tutorials should be made available. Programmers documentation should be available for every module and function, this should be supplemented by doctests where applicable. |
| References | None |

| <a name="nf6">NF-6</a> | Unit test coverage |
|:-----------------------|:-------------------|
| Description | No less than 90% unit test coverage. This should be enforced. |
| References | None |

| <a name="nf7">NF-7</a> | Code formatting |
|:-----------------------|:----------------|
| Description | An automatic code formatting tool should be used as applicable. This should be enforced. |
| References | None |

| <a name="nf8">NF-8</a> | Linting |
|:-----------------------|:--------|
| Description | Strict static analysis should pass with no errors or warnings on _every_ commit to master. This should be enforced. |
| References | None |

| <a name="nf9">NF-9</a> | Continuous integration |
|:-----------------------|:-----------------------|
| Description | A continuous integration tool should be used to enforce NF-6 - NF-8. This should also be used to perform end-to-end and integration tests. |
| References | None |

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
