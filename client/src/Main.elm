port module Main exposing (..)

import Array exposing (Array)
import Browser
import Browser.Events
import Color
import Dict
import Element exposing (..)
import Element.Background as Background
import Element.Font as Font
import Element.Input exposing (button)
import File exposing (File)
import File.Select as Select
import Force
import Graph exposing (Edge, Graph, Node)
import Html exposing (Html)
import Html.Attributes
import Html.Events
import Html.Events.Extra.Mouse as Mouse
import Json.Decode as Json
import Json.Encode
import List.Extra as ListExtra
import ProcessorNameParser exposing (extractNames)
import Task
import Time exposing (toHour, toMinute, toSecond)
import TypedSvg exposing (circle, g, line, rect, svg, text_, title)
import TypedSvg.Attributes
    exposing
        ( class
        , dy
        , fontSize
        , stroke
        , textAnchor
        , transform
        )
import TypedSvg.Attributes.InPx exposing (cx, cy, r, strokeWidth, x1, x2, y1, y2)
import TypedSvg.Core exposing (Svg)
import TypedSvg.Types exposing (AnchorAlignment(..), Length(..), Paint(..), Transform(..), em)
import Yaml.Decode as Yaml


type alias RippleEvent =
    { time : Int
    , signal : Float
    , threshold : Float
    }


type alias LogMessage =
    { time : Time.Posix
    , message : String
    }


type LogEntry
    = DEBUG LogMessage
    | INFO LogMessage
    | STATE LogMessage
    | EVENT LogMessage
    | UPDATE LogMessage
    | WARNING LogMessage
    | ERROR LogMessage
    | FATAL LogMessage


{-| The remote actors with which we communicate
-}
type Actor
    = Bridge
    | Falcon


type FalconMessage
    = Log LogEntry
    | Event (Array RippleEvent)
    | Response ( List String, List String )
    | ErrorMessage String
    | Status Actor Bool String



--     | Bridge ConnectionStatus


type AppStatus
    = AppOk
    | AppError String


type alias DragNode =
    { start : ( Float, Float )
    , current : ( Float, Float )
    , nodeId : Int
    }


type ConnectionStatus
    = ConnectionError String -- Some connection error
    | NotConnected
    | Connected


type ServerStatus
    = NoConnection
    | NoGraph
    | Constructing
    | Preparing
    | Ready
    | Starting
    | Processing
    | Stopping
    | Error


type alias Model =
    { menu : Bool
    , serverStatus : ServerStatus
    , bridgeStatus : ConnectionStatus
    , status : AppStatus -- also Bridge status
    , events : Array RippleEvent
    , graph : Maybe (Graph Entity ())
    , log : List LogEntry
    , drag : Maybe DragNode
    }


init : () -> ( Model, Cmd Msg )
init _ =
    ( { menu = False
      , serverStatus = NoConnection
      , bridgeStatus = NotConnected
      , status = AppOk
      , events = Array.empty
      , graph = Nothing
      , log = []
      , drag = Nothing
      }
    , Cmd.none
    )


type FalconControl
    = FalconStart
    | FalconStop


type Msg
    = MainMenu
    | YamlRequested
    | YamlSelected File
    | YamlLoaded String
    | Recv Json.Value
    | DragStart Int ( Float, Float )
    | DragAt ( Float, Float )
    | DragEnd ( Float, Float )
    | Control FalconControl
    | Noop


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        MainMenu ->
            ( { model | menu = not model.menu }
            , Cmd.none
            )

        YamlRequested ->
            ( model
            , Select.file [ ".yml", ".yaml" ] YamlSelected
            )

        YamlSelected file ->
            ( model
            , Task.perform YamlLoaded <| File.toString file
            )

        YamlLoaded content ->
            case Yaml.fromString decodeFalcon content of
                Ok data ->
                    ( { model | graph = Just data, status = AppOk }, Cmd.none )

                Err err ->
                    case err of
                        Yaml.Parsing result ->
                            ( { model | status = AppError ("Parsing Graph: " ++ result) }
                            , Cmd.none
                            )

                        Yaml.Decoding result ->
                            ( { model | status = AppError ("Decoding Graph: " ++ result) }
                            , Cmd.none
                            )

        Recv data ->
            case Json.decodeValue decodeMessage data of
                Ok (Log log) ->
                    ( { model | log = log :: model.log }, Cmd.none )

                Ok (Event events) ->
                    ( { model | events = Array.append model.events events }, Cmd.none )

                -- Ok (Bridge status) ->
                --     ( { model | bridgeStatus = status }, checkServerStatus )
                Ok (ErrorMessage message) ->
                    ( { model | status = AppError message }, Cmd.none )

                Ok (Response response) ->
                    ( fromResponse model response, Cmd.none )

                Ok (Status _ connected message) ->
                    ( { model | status = updateStatus connected message }, Cmd.none )

                Err err ->
                    ( { model | status = AppError <| Json.errorToString err }, Cmd.none )

        DragStart nodeId drag ->
            ( { model | drag = Just (DragNode drag drag nodeId) }, Cmd.none )

        DragAt position ->
            case model.drag of
                Just { start, nodeId } ->
                    ( { model
                        | graph =
                            Maybe.map
                                (Graph.update nodeId (Maybe.map (moveNode position)))
                                model.graph
                        , drag = Just (DragNode start position nodeId)
                      }
                    , Cmd.none
                    )

                Nothing ->
                    ( { model | drag = Nothing }, Cmd.none )

        DragEnd position ->
            case model.drag of
                Just { nodeId } ->
                    ( { model
                        | graph =
                            Maybe.map
                                (Graph.update nodeId (Maybe.map (moveNode position)))
                                model.graph
                        , drag = Nothing
                      }
                    , Cmd.none
                    )

                Nothing ->
                    ( { model | drag = Nothing }, Cmd.none )

        Control control ->
            ( model, controlServer control )

        Noop ->
            ( model, Cmd.none )


updateStatus : Bool -> String -> AppStatus
updateStatus connected message =
    if connected then
        AppOk

    else
        AppError message


fromResponse : Model -> ( List String, List String ) -> Model
fromResponse model response =
    let
        statusFromString : String -> ServerStatus
        statusFromString status =
            case status of
                "NOGRAPH" ->
                    NoGraph

                "CONSTRUCTING" ->
                    Constructing

                "PREPARING" ->
                    Preparing

                "READY" ->
                    Ready

                "STARTING" ->
                    Starting

                "PROCESSING" ->
                    Processing

                "STOPPING" ->
                    Stopping

                "ERROR" ->
                    Error

                _ ->
                    NoConnection
    in
    case response of
        ( _, [] ) ->
            { model | serverStatus = NoConnection }

        ( [ "graph", "state" ], [ status ] ) ->
            { model | serverStatus = statusFromString status }

        _ ->
            model


view : Model -> Browser.Document Msg
view model =
    { title = "Falcon Client"
    , body =
        [ Element.layoutWith
            { options =
                [ focusStyle
                    { borderColor = Nothing
                    , backgroundColor = Nothing
                    , shadow = Nothing
                    }
                ]
            }
            [ width fill
            , height fill
            ]
            (column
                [ width fill
                , height fill
                ]
                [ topBar model
                , mainApp model
                , statusBar model.status
                ]
            )
        ]
    }


topBar : Model -> Element Msg
topBar model =
    row
        [ width fill
        , alignTop
        , Background.color (rgb255 55 55 55)
        , padding 30
        , spacing 30
        ]
        [ button
            [ Font.color (rgb255 255 255 255) ]
            { onPress = Just MainMenu
            , label =
                text
                    (if model.menu then
                        "X"

                     else
                        "☰"
                    )
            }
        , el
            [ alignLeft
            , Font.color (rgb255 255 255 255)
            ]
            (text "Falcon: Ripple Detection")
        , el
            [ alignRight ]
            (connectionStatus model)
        ]


connectionStatus : Model -> Element Msg
connectionStatus model =
    let
        green =
            rgb255 50 250 50

        red =
            rgb255 250 50 50

        bridgeColour =
            if model.bridgeStatus == Connected then
                Font.color green

            else
                Font.color red

        serverColour =
            if model.serverStatus == NoConnection then
                Font.color red

            else
                Font.color green
    in
    row
        [ spacing 20 ]
        [ el [ Font.color (rgb255 255 255 255) ] (text "Connection:")
        , column
            []
            [ el [ bridgeColour ] (text "Bridge")
            , el [ serverColour ] (text "Server")
            ]
        ]


mainApp : Model -> Element Msg
mainApp model =
    row
        [ width fill
        , height fill
        , alignTop
        , Background.color (rgb255 200 200 200)
        , padding 10
        , spacing 20
        ]
    <|
        List.append
            (if model.menu then
                [ mainMenu ]

             else
                []
            )
            [ displayYAML model
            , mainPlot
            , logArea Time.utc model.log

            -- , window (Window 0 0 150 200 False) [ Html.text "Test" ]
            ]


mainMenu : Element Msg
mainMenu =
    column
        [ width <| maximum 200 fill
        , height fill
        , Background.color (rgb255 255 0 0)
        , padding 10
        , spacing 10
        ]
        [ text "Main Menu"
        ]


fileSelect : Element Msg
fileSelect =
    el [ centerX, centerY ] <|
        inputButton "Load graph from file" YamlRequested


type alias Window =
    { x : Float
    , y : Float
    , width : Float
    , height : Float
    , maximised : Bool
    }


window : Window -> List (Html msg) -> Element msg
window w children =
    html <|
        Html.div
            [ Html.Attributes.style "position" "absolute"
            , Html.Attributes.style "left" (String.fromFloat w.x ++ "px")
            , Html.Attributes.style "top" (String.fromFloat w.y ++ "px")
            , Html.Attributes.style "width" (String.fromFloat w.width ++ "px")
            , Html.Attributes.style "height" (String.fromFloat w.height ++ "px")
            , Html.Attributes.style "background" "lightBlue"
            ]
            children


mainPlot : Element Msg
mainPlot =
    el
        [ width fill
        , height fill
        , Background.color (rgb255 255 255 255)
        ]
        (html <|
            Html.node "event-plot"
                [ Html.Attributes.attribute "name" "main" ]
                []
        )


logArea : Time.Zone -> List LogEntry -> Element Msg
logArea timeZone logs =
    el
        [ width fill
        , height (fill |> maximum 917)
        , alignTop
        , Background.color (rgb255 255 255 255)
        , padding 5
        , scrollbars
        ]
        (text <|
            String.join
                "\n"
                (List.map (logEntryToString timeZone) logs)
        )


logEntryToString : Time.Zone -> LogEntry -> String
logEntryToString timeZone entry =
    let
        time : Time.Posix -> String
        time t =
            String.fromInt (toHour timeZone t)
                ++ ":"
                ++ (String.padLeft 2 '0' <| String.fromInt (toMinute timeZone t))
                ++ ":"
                ++ (String.padLeft 2 '0' <| String.fromInt (toSecond timeZone t))

        message : String -> LogMessage -> String
        message level msg =
            time msg.time ++ " " ++ level ++ ": " ++ msg.message
    in
    case entry of
        DEBUG msg ->
            message "DEBUG" msg

        INFO msg ->
            message "INFO" msg

        STATE msg ->
            message "STATE" msg

        EVENT msg ->
            message "EVENT" msg

        UPDATE msg ->
            message "UPDATE" msg

        WARNING msg ->
            message "WARNING" msg

        ERROR msg ->
            message "ERROR" msg

        FATAL msg ->
            message "FATAL" msg


displayYAML : Model -> Element Msg
displayYAML model =
    el
        [ width <| fill
        , height fill
        , Background.color (rgb255 255 255 255)
        , centerX
        , centerY
        ]
    <|
        case model.graph of
            Nothing ->
                fileSelect

            Just graph ->
                column
                    [ height fill
                    , width fill
                    ]
                    [ row
                        [ width fill
                        , Background.color (rgb255 0 0 0)
                        , padding 5
                        , spacing 10
                        , Font.color (rgb255 255 255 255)
                        ]
                        [ if model.serverStatus == Processing then
                            button
                                []
                                { label = text "⏹"
                                , onPress = Just (Control FalconStop)
                                }

                          else
                            button
                                []
                                { label = text "▶"
                                , onPress = Just (Control FalconStart)
                                }
                        ]
                    , html <|
                        svg
                            [ Html.Attributes.style "display" "block"
                            , Html.Attributes.style "height" "100%"
                            , Html.Attributes.style "width" "100%"
                            ]
                            [ g [ class [ "links" ] ] <|
                                List.map (linkElement graph) <|
                                    Graph.edges graph
                            , g [ class [ "nodes" ] ] <|
                                List.map nodeElement <|
                                    Graph.nodes graph
                            , g [ class [ "labels" ] ] <|
                                List.map labelElement <|
                                    Graph.nodes graph
                            ]
                    ]


linkElement : Graph Entity () -> Edge () -> Svg msg
linkElement graph edge =
    let
        retrieveEntity =
            Maybe.withDefault
                (Force.entity 0 (FalconProcessor (UnknownProcessor "") ""))
                << Maybe.map (.node >> .label)

        source =
            retrieveEntity <| Graph.get edge.from graph

        target =
            retrieveEntity <| Graph.get edge.to graph
    in
    line
        [ strokeWidth 1
        , stroke <| Paint Color.blue
        , x1 source.x
        , y1 source.y
        , x2 target.x
        , y2 target.y
        ]
        []


nodeElement : Node Entity -> Svg Msg
nodeElement node =
    rect
        [ TypedSvg.Attributes.InPx.width 120
        , TypedSvg.Attributes.InPx.height 18
        , TypedSvg.Attributes.InPx.rx 3
        , TypedSvg.Attributes.InPx.x (node.label.x - 60)
        , TypedSvg.Attributes.InPx.y (node.label.y - 9)
        , TypedSvg.Attributes.fill <| Paint <| Color.red
        , stroke <| Paint <| Color.red
        , strokeWidth 7
        , onMouseDown node.id
        ]
        [ title [] [ Html.text node.label.value.name ]
        ]


onMouseDown : Int -> Html.Attribute Msg
onMouseDown nodeId =
    Mouse.onDown (.clientPos >> DragStart nodeId)


labelElement : Node Entity -> Svg msg
labelElement node =
    let
        ( x, y ) =
            ( node.label.x, node.label.y )
    in
    text_
        [ transform [ Translate x y ]
        , dy (em 0.35)
        , textAnchor AnchorMiddle
        , fontSize <| Em 0.5
        ]
        [ TypedSvg.Core.text node.label.value.name ]


inputButton : String -> Msg -> Element Msg
inputButton buttonLabel onPress =
    html <|
        Html.button
            [ Html.Events.onClick onPress ]
            [ Html.text buttonLabel ]


statusBar : AppStatus -> Element Msg
statusBar status =
    let
        bg =
            case status of
                AppOk ->
                    rgb255 220 255 220

                AppError _ ->
                    rgb255 255 50 50

        statusMessage =
            case status of
                AppOk ->
                    "OK"

                AppError err ->
                    "ERROR: " ++ err
    in
    row
        [ width fill
        , alignBottom
        , Background.color bg
        , padding 10
        ]
        [ el [ alignLeft ] (text statusMessage) ]


moveNode : ( Float, Float ) -> Graph.NodeContext Entity () -> Graph.NodeContext Entity ()
moveNode ( x, y ) nodeCtx =
    let
        node =
            nodeCtx.node

        nodeValue =
            nodeCtx.node.label
    in
    { nodeCtx | node = { node | label = { nodeValue | x = x, y = y } } }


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
    | UnknownProcessor String


type alias FalconProcessor =
    { class : FalconProcessorClass
    , name : String
    }


type alias Entity =
    Force.Entity Int { value : FalconProcessor }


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


decodeFalcon : Yaml.Decoder (Graph Entity ())
decodeFalcon =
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
    Yaml.map2 (\proc conn -> { processors = proc, connections = conn })
        (Yaml.field "processors" decodeProcessors)
        (Yaml.field "connections" decodeConnections)
        |> Yaml.andThen toGraph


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
                |> ListExtra.andThen identity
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


decodeMessage : Json.Decoder FalconMessage
decodeMessage =
    let
        pickDecoder : String -> Json.Decoder FalconMessage
        pickDecoder msgType =
            case msgType of
                "Log" ->
                    decodeLogMessage

                "Response" ->
                    decodeResponseMessage

                "Error" ->
                    decodeErrorMessage

                "Status" ->
                    decodeStatusMessage

                _ ->
                    Json.fail ("Not a valid message type: " ++ msgType)
    in
    Json.field "type" Json.string
        |> Json.andThen pickDecoder


decodeResponseMessage : Json.Decoder FalconMessage
decodeResponseMessage =
    let
        listToTuple : List (List String) -> Json.Decoder ( List String, List String )
        listToTuple l =
            case l of
                x :: y :: [] ->
                    Json.succeed ( x, y )

                _ ->
                    Json.fail "Response should contain only 2 elements"
    in
    Json.map Response
        (Json.list
            (Json.list Json.string)
            |> Json.andThen listToTuple
        )



-- {"Log":{"level":"STATE","timestamp":1595431794,"message":"READY"}}


decodeLogMessage : Json.Decoder FalconMessage
decodeLogMessage =
    let
        logLevels =
            Dict.fromList
                [ ( "DEBUG", DEBUG )
                , ( "INFO", INFO )
                , ( "STATE", STATE )
                , ( "EVENT", EVENT )
                , ( "UPDATE", UPDATE )
                , ( "WARNING", WARNING )
                , ( "ERROR", ERROR )
                , ( "FATAL", FATAL )
                ]

        entry : String -> Json.Decoder LogEntry
        entry lvl =
            case Dict.get lvl logLevels of
                Just ctor ->
                    Json.map ctor
                        (Json.map2 LogMessage
                            (Json.map Time.millisToPosix (Json.field "timestamp" Json.int))
                            (Json.field "message" Json.string)
                        )

                Nothing ->
                    Json.fail "Unknown log level"
    in
    Json.map Log (Json.field "level" Json.string |> Json.andThen entry)



-- {"Events":[{"timestamp":6944031,"signal":0.3784312381322367,"threshold":4.352259167358142},...


decodeEventsMessage : Json.Decoder FalconMessage
decodeEventsMessage =
    Json.field "Events" <|
        Json.map Event
            (Json.array
                (Json.map3 RippleEvent
                    (Json.field "timestamp" Json.int)
                    (Json.field "signal" Json.float)
                    (Json.field "threshold" Json.float)
                )
            )


decodeErrorMessage : Json.Decoder FalconMessage
decodeErrorMessage =
    Json.map ErrorMessage
        (Json.field "message" Json.string)


decodeStatusMessage : Json.Decoder FalconMessage
decodeStatusMessage =
    let
        decodeActor : Json.Decoder Actor
        decodeActor =
            Json.string
                |> Json.andThen
                    (\actor ->
                        if actor == "Bridge" then
                            Json.succeed Bridge

                        else if actor == "Falcon" then
                            Json.succeed Falcon

                        else
                            Json.fail "Not a valid actor"
                    )
    in
    Json.map3 Status
        (Json.field "actor" decodeActor)
        (Json.field "connected" Json.bool)
        (Json.field "message" Json.string)



-- SUBSCRIPTIONS AND PORTS


port sendMessage : Json.Encode.Value -> Cmd msg


port messageReceiver : (Json.Value -> msg) -> Sub msg


subscriptions : Model -> Sub Msg
subscriptions model =
    let
        hackFix ( x, y ) =
            ( x - 10, y - 140 )
    in
    case model.drag of
        Nothing ->
            messageReceiver Recv

        Just _ ->
            Sub.batch
                [ Browser.Events.onMouseMove
                    (Json.map (.clientPos >> hackFix >> DragAt) Mouse.eventDecoder)
                , Browser.Events.onMouseUp
                    (Json.map (.clientPos >> hackFix >> DragEnd) Mouse.eventDecoder)
                , messageReceiver Recv
                ]



-- INTEROP UTILITIES


checkServerStatus : Cmd msg
checkServerStatus =
    sendMessage
        (Json.Encode.list identity
            [ Json.Encode.string "graph"
            , Json.Encode.string "state"
            ]
        )


controlServer : FalconControl -> Cmd msg
controlServer command =
    let
        action =
            case command of
                FalconStart ->
                    Json.Encode.string "start"

                FalconStop ->
                    Json.Encode.string "stop"
    in
    sendMessage (Json.Encode.list identity [ Json.Encode.string "graph", action ])



-- MAIN PROGRAM


main : Program () Model Msg
main =
    Browser.document
        { init = init
        , view = view
        , update = update
        , subscriptions = subscriptions
        }
