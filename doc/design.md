# Falcon UI Design Document

## Context

<img alt="Falcon GUI client context" src="images/context.svg" style="width:90%;" load="lazy" />

## Goals



## Non-Goals

## Milestones

## Functional Requirements

1. Display real-time plot of events so that a skilled user can 
1. Plot of events should have limited time-travel (back in time)
1. User should be able to see log messages 
1. User should be able to adjust these parameters:
    * detection threshold (Ranging from x to y inclusive)
    * toggle output triggers
1. Provide a graphical interface for creating a "real-time processing graph"
    * See [documentation](/#)


## Non-functional Requirements

### Performance

### Security

### Quality

### Constraints

1. Must run on a reasonable laptop computer running one of these environments:
   * Windows 10
   * GNU/Linux

1. Must be able to interface with these technologies:
   * ZeroMQ
   * YAML

## Proposed Design

## Alternative Designs

## Open Questions
1. Is the Falcon server ZeroMQ API documented?
1. Falcon does the ripple event detection? What is published?
1. What is the range of detection thresholds?
1. Is the real-time processing graph documented? Examples?
1. Should the ripple detection app be based on the existing "...sepatate Python application that plots the processed data stream..."?
