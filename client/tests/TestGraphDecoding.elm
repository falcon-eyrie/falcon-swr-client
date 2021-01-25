module TestGraphDecoding exposing (suite)

import Dict
import Expect
import FalconGraph exposing (FalconGraph, loadGraph)
import FalconProcessor exposing (FalconProcessor, saveConnector)
import Graph
import Test exposing (Test, describe, test)
import Yaml.Decode exposing (Value, fromString, value)


simpleGraph : String
simpleGraph =
    """
falcon:
  version: 1.0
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


graphFragment : String
graphFragment =
    """
falcon:
  version: 1.0
graph:
  processors:
    source:
      class: NlxReader
    ripple_filter (1-2):
      class: MultiChannelFilter
    HIPPOCAMPUS_detector:
      class: RippleDetector
  connections:
    - source.hp=ripple_filter1.data
    - source.cx=ripple_filter2.data
    - ripple_filter1.data=HIPPOCAMPUS_detector.data.0
    - ripple_filter2.data=HIPPOCAMPUS_detector.data.1
options:
"""


misoFragment : String
misoFragment =
    """
falcon:
  version: 1.0
graph:
  processors:
    upstream (1-2):
      class: UpStream
    downstream:
      class: DownStream

  connections:
    - upstream(1-2).out=p:in(1-2).f:downstream
options:
"""


suite : Test
suite =
    let
        simple : Maybe FalconGraph
        simple =
            loadGraph simpleGraph |> Result.toMaybe

        complex : Maybe FalconGraph
        complex =
            loadGraph graphFragment |> Result.toMaybe

        miso : Maybe FalconGraph
        miso =
            loadGraph misoFragment |> Result.toMaybe
    in
    describe "decoding graphs"
        [ test "simple size" <|
            \_ ->
                Expect.equal 2 <|
                    Maybe.withDefault 0 <|
                        Maybe.map (Graph.size << .graph) simple
        , test "complex size" <|
            \_ ->
                Expect.equal 4 <|
                    Maybe.withDefault 0 <|
                        Maybe.map (Graph.size << .graph) complex
        , test "miso size" <|
            \_ ->
                Expect.equal 3 <|
                    Maybe.withDefault 0 <|
                        Maybe.map (Graph.size << .graph) miso
        , test "simple: check first node" <|
            \_ ->
                let
                    result : Maybe FalconProcessor
                    result =
                        Maybe.andThen (Graph.get 0 << .graph) simple
                            |> Maybe.map (.value << .label << .node)

                    expected : FalconProcessor
                    expected =
                        FalconProcessor "sink" "ZMQSerializer" [] Dict.empty
                in
                Expect.equal (Just expected) result
        , test "simple: check second node" <|
            \_ ->
                let
                    result : Maybe FalconProcessor
                    result =
                        Maybe.map (.value << .label << .node) <|
                            Maybe.andThen (Graph.get 1 << .graph) simple

                    expected : Maybe FalconProcessor
                    expected =
                        fromString value "4"
                            |> Result.toMaybe
                            |> Maybe.map
                                (\value4 ->
                                    FalconProcessor "source" "NlxReader" [] (Dict.fromList [ ( "some option", value4 ) ])
                                )
                in
                Expect.equal expected result
        , test "miso: check multi-in" <|
            \_ ->
                let
                    result : List String
                    result =
                        Maybe.map
                            (List.map
                                (\e ->
                                    String.join "="
                                        [ saveConnector <| Tuple.first e.label
                                        , saveConnector <| Tuple.second e.label
                                        ]
                                )
                                << Graph.edges
                                << .graph
                            )
                            miso
                            |> Maybe.withDefault []

                    expected : List String
                    expected =
                        [ "p:out.f:upstream2=p:in2.f:downstream"
                        , "p:out.f:upstream1=p:in1.f:downstream"
                        ]
                in
                Expect.equal result expected
        , test "complex: roundtrip connections" <|
            \_ ->
                let
                    result : List String
                    result =
                        Maybe.map
                            (List.map
                                (\e ->
                                    String.join "="
                                        [ saveConnector <| Tuple.first e.label
                                        , saveConnector <| Tuple.second e.label
                                        ]
                                )
                                << Graph.edges
                                << .graph
                            )
                            complex
                            |> Maybe.withDefault []

                    expected : List String
                    expected =
                        [ "p:cx.f:source=p:data.f:ripple_filter2"
                        , "p:hp.f:source=p:data.f:ripple_filter1"
                        , "p:data.f:ripple_filter2=s:1.p:data.f:HIPPOCAMPUS_detector"
                        , "p:data.f:ripple_filter1=s:0.p:data.f:HIPPOCAMPUS_detector"
                        ]
                in
                Expect.equal result expected
        ]
