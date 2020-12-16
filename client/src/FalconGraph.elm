module FalconGraph exposing (FalconGraph, loadGraph)

import Dict
import Force
import Graph exposing (Edge, Graph, Node)
import ProcessorNameParser exposing (extractNames)
import Yaml.Decode as Yaml


type FalconProcessorClass
    = NlxPureReader
    | NlxReader
    | NlxParser
    | FileSerializer
    | ZMQSerializer
    | MultiChannelFilter
    | EventFilter
    | Distributor
    | RippleDetector
    | EventLogger
    | SerialOutput
    | DummySink
    | EventSource
    | EventConverter
    | EventDelayed
    | UnknownProcessor String


type alias FalconProcessor =
    { class : FalconProcessorClass
    , name : String
    }


type alias Entity =
    Force.Entity Int { value : FalconProcessor }


type alias FalconGraph =
    Graph Entity ()


loadGraph : String -> Result String FalconGraph
loadGraph raw =
    let
        errorMessage : Yaml.Error -> String
        errorMessage err =
            case err of
                Yaml.Parsing msg ->
                    "Parsing graph: " ++ msg

                Yaml.Decoding msg ->
                    "Decoding graph: " ++ msg
    in
    Result.mapError errorMessage <| Yaml.fromString decodeFalconGraph raw


falconProcessorClasses : Dict.Dict String FalconProcessorClass
falconProcessorClasses =
    Dict.fromList
        [ ( "NlXPureReader", NlxPureReader )
        , ( "NlxReader", NlxReader )
        , ( "NlxParser", NlxParser )
        , ( "FileSerializer", FileSerializer )
        , ( "ZMQSerializer", ZMQSerializer )
        , ( "MultiChannelFilter", MultiChannelFilter )
        , ( "EventFilter", EventFilter )
        , ( "Distributor", Distributor )
        , ( "RippleDetector", RippleDetector )
        , ( "EventLogger", EventLogger )
        , ( "SerialOutput", SerialOutput )
        , ( "DummySink", DummySink )
        , ( "EventSource", EventSource )
        , ( "EventConverter", EventConverter )
        ]


stringToProcessor : String -> String -> FalconProcessor
stringToProcessor className =
    case Dict.get className falconProcessorClasses of
        Just class ->
            FalconProcessor class

        Nothing ->
            FalconProcessor (UnknownProcessor className)


processorClassToString : FalconProcessorClass -> String
processorClassToString class =
    let
        unknownName : String
        unknownName =
            case class of
                UnknownProcessor name ->
                    ": " ++ name

                _ ->
                    ""
    in
    Dict.toList falconProcessorClasses
        |> List.filter (\( _, c ) -> c == class)
        |> List.map Tuple.first
        |> List.head
        |> Maybe.withDefault ("Unknown Processor" ++ unknownName)


decodeFalconGraph : Yaml.Decoder FalconGraph
decodeFalconGraph =
    let
        makeEdge :
            Maybe Entity
            -> Maybe Entity
            -> Maybe (Edge ())
        makeEdge from to =
            Maybe.andThen
                (\fromNode ->
                    Maybe.map
                        (\toNode -> Edge fromNode.id toNode.id ())
                        to
                )
                from

        toGraph :
            { processors : Dict.Dict String Entity
            , connections : List ( String, String )
            }
            -> Yaml.Decoder (Graph Entity ())
        toGraph def =
            let
                edges =
                    def.connections
                        |> List.map
                            (\( from, to ) ->
                                makeEdge
                                    (Dict.get from def.processors)
                                    (Dict.get to def.processors)
                            )

                links =
                    edges
                        |> List.filterMap identity
                        |> List.map
                            (\{ from, to } ->
                                { source = from
                                , target = to
                                , distance = 120
                                , strength = Nothing
                                }
                            )

                forces =
                    [ Force.customLinks 1 links
                    , Force.manyBodyStrength -120 <| List.map .id <| Dict.values def.processors
                    , Force.center 250 400
                    ]
            in
            if List.member Nothing edges then
                Yaml.fail "connections do not agree with processors"

            else
                Yaml.succeed <|
                    Graph.fromNodesAndEdges
                        (def.processors
                            |> Dict.values
                            |> Force.computeSimulation (Force.simulation forces)
                            |> List.map (\node -> Node node.id node)
                        )
                        (edges
                            |> List.filterMap identity
                        )
    in
    Yaml.field "graph"
        (Yaml.map2 (\proc conn -> { processors = proc, connections = conn })
            (Yaml.field "processors" decodeProcessors)
            (Yaml.field "connections" decodeConnections)
            |> Yaml.andThen toGraph
        )


decodeConnections : Yaml.Decoder (List ( String, String ))
decodeConnections =
    let
        listToTuple : List String -> Maybe ( String, String )
        listToTuple strs =
            case strs of
                fst :: snd :: [] ->
                    Just ( String.trim fst, String.trim snd )

                _ ->
                    Nothing

        split : String -> Yaml.Decoder ( String, String )
        split s =
            let
                procPair =
                    String.split "=" s
                        |> List.map (String.split "." >> List.head)
                        |> List.filterMap identity
            in
            case listToTuple procPair of
                Just pair ->
                    Yaml.succeed pair

                _ ->
                    Yaml.fail ("Cannot determine connections from '" ++ s ++ "'")
    in
    Yaml.list (Yaml.string |> Yaml.andThen split)


decodeProcessors : Yaml.Decoder (Dict.Dict String Entity)
decodeProcessors =
    let
        spread : FalconProcessor -> List FalconProcessor
        spread p =
            extractNames p.name
                |> List.map (\name -> FalconProcessor p.class name)

        constructProcessors :
            Dict.Dict String (String -> FalconProcessor)
            -> Yaml.Decoder (Dict.Dict String Entity)
        constructProcessors d =
            Dict.toList d
                |> List.map (\( name, ctor ) -> (ctor >> spread) name)
                |> List.concat
                |> List.indexedMap
                    (\i p ->
                        ( p.name
                        , Force.entity i (FalconProcessor p.class p.name)
                        )
                    )
                |> Dict.fromList
                |> Yaml.succeed
    in
    Yaml.dict
        (Yaml.field "class" <| Yaml.map stringToProcessor Yaml.string)
        |> Yaml.andThen constructProcessors
