module FalconGraph exposing (FalconGraph, loadGraph, saveGraph)

import Basics.Extra exposing (uncurry)
import Dict
import FalconProcessor exposing (FalconConnector, FalconProcessor, parseConnector, parseProcessor)
import Force
import Graph exposing (Edge, Graph, Node)
import List.Extra as ListE
import Yaml.Decode as Yaml
import Yaml.Encode as Encode


type alias Entity =
    Force.Entity Int { value : FalconProcessor }


type alias FalconGraph =
    Graph Entity ( FalconConnector, FalconConnector )


type alias Link =
    { source : Int
    , target : Int
    , distance : Float
    , strength : Maybe Float
    }


loadGraph : String -> Result String FalconGraph
loadGraph yaml =
    let
        errorMessage : Yaml.Error -> String
        errorMessage err =
            case err of
                Yaml.Parsing msg ->
                    "Parsing graph: " ++ msg

                Yaml.Decoding msg ->
                    "Decoding graph: " ++ msg
    in
    Yaml.fromString decodeFalconGraph yaml
        |> Result.mapError errorMessage



-- |> Result.andThen Graph.checkAcyclic


{-| -- saveGraph : FalconGraph -> String
-- saveGraph graph =
-- Encode.record
-- |> Encode.toString 4
-}
saveGraph : FalconGraph -> String
saveGraph _ =
    ""


makeGraph : List FalconProcessor -> List ( FalconConnector, FalconConnector ) -> FalconGraph
makeGraph processors connectors =
    let
        checkConnected : ( FalconProcessor, FalconProcessor, ( FalconConnector, FalconConnector ) ) -> Bool
        checkConnected ( p1, p2, ( c1, c2 ) ) =
            (p1.name == c1.processor && p2.name == c2.processor)
                || (p2.name == c1.processor && p1.name == c2.processor)

        whereIs : FalconProcessor -> List FalconProcessor -> Maybe Int
        whereIs p ps =
            List.indexedMap Tuple.pair ps
                |> ListE.find (\( _, proc ) -> proc.name == p.name)
                |> Maybe.map Tuple.first

        edges : List (Edge ( FalconConnector, FalconConnector ))
        edges =
            ListE.lift3 (\p1 p2 conn -> ( p1, p2, conn ))
                processors
                processors
                connectors
                |> List.filter checkConnected
                |> List.map (\( p1, p2, cs ) -> ( whereIs p1 processors, whereIs p2 processors, cs ))
                |> List.filterMap
                    (\ps ->
                        case ps of
                            ( Just a, Just b, cs ) ->
                                Just ( a, b, cs )

                            _ ->
                                Nothing
                    )
                |> List.map (\( p1, p2, cs ) -> Edge p1 p2 cs)

        links : List Link
        links =
            List.map (\edge -> Link edge.from edge.to 120 Nothing) edges

        forces : List (Force.Force Int)
        forces =
            [ Force.customLinks 1 links
            , Force.manyBodyStrength -120 <| List.range 0 (List.length processors)
            , Force.center 250 400
            ]
    in
    Graph.fromNodesAndEdges
        (List.indexedMap Force.entity processors
            |> Force.computeSimulation (Force.simulation forces)
            |> List.map (\node -> Node node.id node)
        )
        edges


decodeFalconGraph : Yaml.Decoder FalconGraph
decodeFalconGraph =
    Yaml.map2 always
        (Yaml.field "graph" <|
            Yaml.map2 makeGraph
                (Yaml.field "processors" decodeProcessors)
                (Yaml.field "connections" decodeConnections)
        )
        (Yaml.at [ "falcon", "version" ] Yaml.float)


decodeConnections : Yaml.Decoder (List ( FalconConnector, FalconConnector ))
decodeConnections =
    let
        listToTuple : List a -> Maybe ( a, a )
        listToTuple xs =
            case xs of
                fst :: snd :: [] ->
                    Just ( fst, snd )

                _ ->
                    Nothing

        endPoints : String -> Maybe (List ( FalconConnector, FalconConnector ))
        endPoints s =
            String.split "=" s
                |> List.map parseConnector
                |> listToTuple
                |> Maybe.map (uncurry ListE.zip)

        parse : String -> Yaml.Decoder (List ( FalconConnector, FalconConnector ))
        parse s =
            case endPoints s of
                Just connectors ->
                    Yaml.succeed connectors

                _ ->
                    Yaml.fail ("Cannot determine connections from '" ++ s ++ "'")

        flatten : List (List a) -> Yaml.Decoder (List a)
        flatten xs =
            ListE.andThen identity xs
                |> Yaml.succeed
    in
    Yaml.list (Yaml.string |> Yaml.andThen parse)
        |> Yaml.andThen flatten


decodeProcessors : Yaml.Decoder (List FalconProcessor)
decodeProcessors =
    let
        createProcessor : ( String, String ) -> List FalconProcessor
        createProcessor ( name, class ) =
            parseProcessor name
                |> List.map (\n -> FalconProcessor n class [])
    in
    Yaml.dict
        (Yaml.field "class" Yaml.string)
        |> Yaml.andThen
            (Yaml.succeed
                << ListE.andThen identity
                << List.map createProcessor
                << Dict.toList
            )
