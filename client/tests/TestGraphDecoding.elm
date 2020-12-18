module TestGraphDecoding exposing (suite)

import Expect
import FalconGraph exposing (FalconGraph, loadGraph)
import FalconProcessor exposing (FalconProcessor)
import Graph
import Test exposing (Test, describe, test)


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
    in
    describe "decoding graphs"
        [ test "simple size" <|
            \_ ->
                Expect.equal 2 <|
                    Maybe.withDefault 0 <|
                        Maybe.map Graph.size simple
        , test "check first node" <|
            \_ ->
                let
                    result : Maybe FalconProcessor
                    result =
                        Maybe.map (.value << .label << .node) <|
                            Maybe.andThen (Graph.get 0) simple

                    expected : FalconProcessor
                    expected =
                        FalconProcessor "sink" "ZMQSerializer" []
                in
                Expect.equal (Just expected) result
        , test "check second node" <|
            \_ ->
                let
                    result : Maybe FalconProcessor
                    result =
                        Maybe.map (.value << .label << .node) <|
                            Maybe.andThen (Graph.get 1) simple

                    expected : FalconProcessor
                    expected =
                        FalconProcessor "source" "NlxReader" []
                in
                Expect.equal (Just expected) result
        ]
