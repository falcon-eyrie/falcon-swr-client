port module Main exposing (..)

-- import TypedSvg
-- import TypedSvg.Attributes exposing (class, viewBox, stroke)
-- import TypedSvg.Attributes.InPx exposing (strokeWidth, x1, x2, y1, y2)
-- import TypedSvg.Types exposing (Paint(..))
-- import Color exposing (Color)

import Browser
import Dict
import DrawGraph
import Element exposing (..)
import Element.Background as Background
import Element.Font as Font
import Element.Input exposing (button, labelAbove, multiline)
import File exposing (File)
import File.Select as Select
import Graph exposing (Edge, Graph)
import Html
import Html.Events
import Json.Decode as Json
import LineChart
import List.Extra as ListExtra
import ProcessorNameParser exposing (extractNames)
import Task
import Time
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


type FalconMessage
    = Log LogEntry
    | Event (List RippleEvent)


type AppStatus
    = AppOk
    | AppError String


type alias Model =
    { menu : Bool
    , status : AppStatus
    , events : List RippleEvent
    , graph : Maybe (Graph FalconProcessor ())
    , log : List LogEntry
    }


init : () -> ( Model, Cmd Msg )
init _ =
    ( { menu = False
      , status = AppOk
      , events = []
      , graph = Nothing
      , log = []
      }
    , Cmd.none
    )


type Msg
    = MainMenu
    | YamlRequested
    | YamlSelected File
    | YamlLoaded String
    | Recv String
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
            case Json.decodeString decodeMessage data of
                Ok (Log log) ->
                    ( { model | log = log :: model.log }, Cmd.none )

                Ok (Event events) ->
                    ( { model | events = model.events ++ events }, Cmd.none )

                Err err ->
                    ( { model | status = AppError <| Json.errorToString err }, Cmd.none )

        Noop ->
            ( model, Cmd.none )


view : Model -> Browser.Document Msg
view model =
    { title = "Falcon Client"
    , body =
        [ Element.layout
            [ width fill
            , height fill
            ]
            (column
                [ width fill
                , height fill
                ]
                [ topBar model.menu
                , mainApp model
                , statusBar model.status
                ]
            )
        ]
    }


topBar : Bool -> Element Msg
topBar show_menu_icon =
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
                    (if show_menu_icon then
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
            [ alignRight
            , Font.color (rgb255 0 255 0)
            ]
            (text "[ connection status ]")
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
            [ mainPlot model.events
            , displayYAML model.graph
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
        inputButton "Load Falcon graph from file" YamlRequested


mainPlot : List RippleEvent -> Element Msg
mainPlot events =
    el
        [ width <| fillPortion 3
        , Background.color (rgb255 195 195 190)
        ]
    <|
        html <|
            LineChart.view1 (toFloat << .time) .signal events


displayYAML : Maybe (Graph FalconProcessor ()) -> Element Msg
displayYAML yaml =
    el
        [ width <| fillPortion 2
        , height <| maximum 800 fill
        , Background.color (rgb255 150 150 150)
        , centerX
        , centerY
        ]
    <|
        case yaml of
            Nothing ->
                fileSelect

            Just graph ->
                html <| DrawGraph.drawGraph



-- html <|
--     TypedSvg.svg [ viewBox 0 0 800 400 ]
--         [ TypedSvg.g [ class [ "links" ] ] <|
--             List.map (linkElement graph) <|
--                 Graph.edges graph
--         , TypedSvg.g [ class [ "nodes" ] ] <|
--             List.map nodeElement <|
--                 Graph.vertices graph
--         ]
-- linkElement : Graph FalconProcessor () -> Edge FalconProcessor () -> Svg msg
-- linkElement graph edge =
--     let
--         source
--     in
--         TypedSvg.line
--             [ strokeWidth 1
--             , stroke <| Paint <| Color.rgba 0.8 0 0 0.5
--             , x1 source.x
--             , y1 source.y
--             , x2 target.x
--             , y2 target.y
--             ]
--             []
-- multiline
--     [ height <| maximum 800 fill ]
--     { onChange = \_ -> Noop
--     , text = String.join ", " (Graph.vertices graph |> List.map .name)
--     , placeholder = Nothing
--     , label = labelAbove [] (text "Falcon Graph")
--     , spellcheck = False
--     }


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



-- type alias FalconGraph =
--     { processors : List FalconProcessor
--     , connections : List ( String, String )
--     }


decodeFalcon : Yaml.Decoder (Graph FalconProcessor ())
decodeFalcon =
    let
        makeEdge :
            Maybe FalconProcessor
            -> Maybe FalconProcessor
            -> Maybe (Edge FalconProcessor ())
        makeEdge from to =
            case from of
                Just fromNode ->
                    case to of
                        Just toNode ->
                            Just (Edge fromNode toNode ())

                        Nothing ->
                            Nothing

                Nothing ->
                    Nothing

        toGraph :
            { processors : Dict.Dict String FalconProcessor
            , connections : List ( String, String )
            }
            -> Yaml.Decoder (Graph FalconProcessor ())
        toGraph def =
            let
                edges =
                    def.connections
                        |> List.map
                            (\( from, to ) ->
                                makeEdge (Dict.get from def.processors) (Dict.get to def.processors)
                            )
            in
            if List.member Nothing edges then
                Yaml.fail "connections do not agree with processors"

            else
                Yaml.succeed <|
                    Graph.fromVerticesAndEdges
                        (def.processors
                            |> Dict.toList
                            |> List.map (\( _, proc ) -> proc)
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


decodeProcessors : Yaml.Decoder (Dict.Dict String FalconProcessor)
decodeProcessors =
    let
        spread : FalconProcessor -> List FalconProcessor
        spread p =
            extractNames p.name
                |> List.map (\name -> FalconProcessor p.class name)

        dc :
            Dict.Dict String (String -> FalconProcessor)
            -> Yaml.Decoder (Dict.Dict String FalconProcessor)
        dc d =
            Dict.toList d
                |> List.map (\( name, ctor ) -> (ctor >> spread) name)
                |> ListExtra.andThen identity
                |> List.map (\p -> ( p.name, p ))
                |> Dict.fromList
                |> Yaml.succeed
    in
    Yaml.dict
        (Yaml.field "class" <| Yaml.map stringToProcessor Yaml.string)
        |> Yaml.andThen dc


decodeMessage : Json.Decoder FalconMessage
decodeMessage =
    Json.oneOf
        [ decodeLogMessage
        , decodeEventsMessage
        ]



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
    Json.field "Log" <|
        Json.map Log (Json.field "level" Json.string |> Json.andThen entry)



-- {"Events":[{"timestamp":6944031,"signal":0.3784312381322367,"threshold":4.352259167358142},...


decodeEventsMessage : Json.Decoder FalconMessage
decodeEventsMessage =
    Json.field "Events" <|
        Json.map Event
            (Json.list
                (Json.map3 RippleEvent
                    (Json.field "timestamp" Json.int)
                    (Json.field "signal" Json.float)
                    (Json.field "threshold" Json.float)
                )
            )



-- SUBSCROPTIONS


port sendMessage : String -> Cmd msg


port messageReceiver : (String -> msg) -> Sub msg


subscriptions : Model -> Sub Msg
subscriptions _ =
    messageReceiver Recv


main : Program () Model Msg
main =
    Browser.document
        { init = init
        , view = view
        , update = update
        , subscriptions = subscriptions
        }
