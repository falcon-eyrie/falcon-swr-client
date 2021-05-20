module TestGraphEncoding exposing (suite)

import Expect
import FalconGraph exposing (FalconGraph, loadGraph, saveGraph)
import Graph
import Test exposing (Test, describe, test)


simpleGraph : String
simpleGraph =
    """
falcon:
  version: 1
graph:
  processors:
    source:
      class: NlxReader
    sink:
      class: ZMQSerializer
  connections:
    - source.hp=sink.data
options:
  source:
    options:
     some option: 4
"""


suite : Test
suite =
    let
        simple : Maybe FalconGraph
        simple =
            loadGraph 0 0 simpleGraph
                |> Result.toMaybe

        simpleRoundTrip : Maybe FalconGraph
        simpleRoundTrip =
            Maybe.andThen (Result.toMaybe << loadGraph 0 0 << saveGraph) simple
    in
    describe "Round trip simple graph"
        [ test "round-tripped has 2 nodes" <|
            \_ ->
                Expect.equal 2 <|
                    Maybe.withDefault 0 <|
                        Maybe.map (Graph.size << .graph) simpleRoundTrip
        ]
