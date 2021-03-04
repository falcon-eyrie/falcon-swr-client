module Main exposing (main)

import Browser
import Dict
import Element exposing (..)
import Element.Background as Background
import Element.Font as Font
import Element.Input as Input
import FalconControl as FC
import FalconGraph as FG
import File exposing (File)
import File.Select as Select
import Html
import Html.Attributes as HA
import Html.Events
import Json.Decode as Json
import Status
import Task
import Time exposing (toHour, toMinute, toSecond)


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
    | Response ( List String, List String )
    | Ack String
    | StatusMessage Status.Actor Bool String
    | UiMessage String ( Float, Float ) ( Float, Float )


type Connection
    = NotConnected String
    | Connecting String
    | Connected String


type alias Model =
    { status : Status.Status
    , falcon : Connection
    , graph : Maybe FG.FalconGraph
    , log : List LogEntry
    , resources : List String
    , viewportSize : { width : Int, height : Int }
    }


type Msg
    = YamlRequested
    | YamlSelected File
    | YamlLoaded String
    | Recv Json.Value
    | GraphControl FG.GraphMsg
    | ChangeServerInput String
    | Connect
    | Disconnect
    | SelectResource String
    | StartGraph
    | StopGraph
    | DestroyGraph


init : { width : Float, height : Float } -> ( Model, Cmd Msg )
init viewport =
    ( { status = Status.init
      , falcon = NotConnected ""
      , graph = Nothing
      , log = []
      , resources = []
      , viewportSize = { width = truncate viewport.width, height = truncate viewport.height }
      }
    , Cmd.none
    )


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        YamlRequested ->
            ( model
            , Select.file [ ".yml", ".yaml" ] YamlSelected
            )

        YamlSelected file ->
            ( model
            , Task.perform YamlLoaded <| File.toString file
            )

        YamlLoaded content ->
            ( model, FC.build content )

        Recv data ->
            nativeReceive model data

        GraphControl graphMsg ->
            case Maybe.map (FG.update graphMsg) model.graph of
                Just ( updatedGraph, cmd ) ->
                    ( { model | graph = Just updatedGraph }, cmd )

                _ ->
                    ( model, Cmd.none )

        ChangeServerInput addrs ->
            ( { model | falcon = NotConnected addrs }, Cmd.none )

        Connect ->
            case model.falcon of
                NotConnected "" ->
                    ( { model | falcon = Connecting "localhost" }
                    , FC.connect "localhost"
                    )

                _ ->
                    ( { model | falcon = connecting model.falcon }
                    , FC.connect (address model.falcon)
                    )

        Disconnect ->
            ( { model | falcon = disconnect model.falcon, graph = Nothing, resources = [] }
            , FC.disconnect
            )

        SelectResource res ->
            ( model, FC.getGraph res )

        StartGraph ->
            ( model, FC.start )

        StopGraph ->
            ( model, FC.stop )

        DestroyGraph ->
            ( model, FC.destroy )


guiLoadGraph : Model -> String -> Model
guiLoadGraph model graphText =
    case FG.loadGraph graphText of
        Ok data ->
            { model
                | graph = Just data
                , status = Status.resetError model.status
            }

        Err err ->
            { model
                | status =
                    Status.setError model.status err
            }


disconnect : Connection -> Connection
disconnect c =
    case c of
        Connected addr ->
            NotConnected addr

        _ ->
            c


connecting : Connection -> Connection
connecting c =
    case c of
        NotConnected addr ->
            Connecting addr

        _ ->
            c


connected : Connection -> Connection
connected c =
    case c of
        Connecting addr ->
            Connected addr

        _ ->
            c


address : Connection -> String
address c =
    case c of
        NotConnected addr ->
            addr

        Connecting addr ->
            addr

        Connected addr ->
            addr


nativeReceive : Model -> Json.Value -> ( Model, Cmd Msg )
nativeReceive model data =
    case Json.decodeValue decodeMessage data of
        Ok (Log log) ->
            ( { model | log = log :: model.log }, Cmd.none )

        Ok (Response response) ->
            fromResponse model response

        Ok (Ack "connected") ->
            ( { model | status = Status.update model.status Status.Falcon True "", falcon = connected model.falcon }
            , FC.resources
            )

        Ok (Ack "disconnected") ->
            ( { model | status = Status.update model.status Status.Falcon False "" }
            , Cmd.none
            )

        Ok (Ack _) ->
            ( model, Cmd.none )

        Ok (StatusMessage actor isConnected message) ->
            ( { model
                | status = Status.update model.status actor isConnected message
              }
            , Cmd.none
            )

        Ok (UiMessage "window" _ ( w, h )) ->
            ( { model | viewportSize = { width = truncate w, height = truncate h } }, Cmd.none )

        Ok (UiMessage "graph-view" _ ( w, h )) ->
            ( { model | graph = Maybe.map (FG.resize w h) model.graph }, Cmd.none )

        Ok (UiMessage _ _ _) ->
            ( model, Cmd.none )

        Err err ->
            ( { model
                | status = Status.setError model.status <| Json.errorToString err
              }
            , Cmd.none
            )


fromResponse : Model -> ( List String, List String ) -> ( Model, Cmd Msg )
fromResponse model response =
    case response of
        ( [ "graph", "state" ], [ status ] ) ->
            ( { model | status = Status.update model.status Status.Falcon True status }, Cmd.none )

        ( [ "graph", "build", _ ], [ status ] ) ->
            case status of
                "OK" ->
                    ( model, FC.graphDefinition )

                _ ->
                    ( { model | status = Status.update model.status Status.Falcon True status }, Cmd.none )

        ( [ "graph", "destroy" ], [ status ] ) ->
            case status of
                "OK" ->
                    ( { model | graph = Nothing }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        ( [ "graph", "yaml" ], [ yaml ] ) ->
            ( guiLoadGraph model yaml, Cmd.none )

        ( [ "resources", "list" ], resources ) ->
            ( { model
                | resources =
                    List.map
                        (\r ->
                            if String.endsWith "\n" r then
                                String.dropRight 1 r

                            else
                                r
                        )
                        resources
              }
            , Cmd.none
            )

        ( [ "resources", "graphs", _ ], [ graph ] ) ->
            ( guiLoadGraph model graph, Cmd.none )

        _ ->
            ( model, Cmd.none )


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
        , padding 20
        , spacing 30
        ]
        [ el
            [ alignLeft
            , Font.color (rgb255 255 255 255)
            ]
            (text "Falcon: Ripple Detection")
        , el
            [ alignRight ]
            (connectionStatus model)
        ]


addressInput : Connection -> Input.Label Msg -> Element Msg
addressInput connection label =
    case connection of
        NotConnected a ->
            row
                [ spacing 20
                , width fill
                ]
                [ Input.text
                    []
                    { label = label
                    , onChange = ChangeServerInput
                    , placeholder = Just (Input.placeholder [] (text "localhost"))
                    , text = a
                    }
                , Input.button
                    [ Font.color (rgb255 0 255 0) ]
                    { onPress = Just Connect
                    , label = text "🔗"
                    }
                ]

        Connecting a ->
            el
                [ Font.color (rgb255 255 255 255) ]
                (text ("Connecting to... (" ++ a ++ ")"))

        Connected a ->
            row
                [ Font.color (rgb255 255 255 255)
                , spacing 20
                ]
                [ text ("Connected to " ++ a)
                , Input.button
                    [ Font.color (rgb255 255 0 0) ]
                    { onPress = Just Disconnect
                    , label = text "×"
                    }
                ]


connectionStatus : Model -> Element Msg
connectionStatus model =
    let
        green =
            rgb255 50 250 50

        red =
            rgb255 250 50 50

        bridgeColour =
            if model.status.bridgeStatus then
                Font.color green

            else
                Font.color red

        serverColour =
            if model.status.falconStatus == Nothing then
                Font.color red

            else
                Font.color green

        label : Input.Label Msg
        label =
            Input.labelLeft
                [ Font.color (rgb255 255 255 255) ]
                (text "Falcon Connection:")
    in
    row
        [ spacing 20 ]
        [ addressInput model.falcon label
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
        [ displayResource model
        , mainPlot model.viewportSize.height
        , logArea model.viewportSize.height Time.utc model.log
        ]


fileSelect : Element Msg
fileSelect =
    el [ centerX, centerY ] <|
        inputButton "Load graph from file" YamlRequested


mainPlot : Int -> Element Msg
mainPlot viewportHeight =
    el
        [ width fill
        , height (fill |> maximum (viewportHeight - 146))
        , Background.color (rgb255 255 255 255)
        ]
        (html <|
            Html.node "event-plot"
                [ HA.attribute "name" "main" ]
                []
        )


logArea : Int -> Time.Zone -> List LogEntry -> Element Msg
logArea viewportHeight timeZone logs =
    el
        [ width fill
        , height (fill |> maximum (viewportHeight - 146))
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


displayResource : Model -> Element Msg
displayResource model =
    let
        clickableResource : String -> Element Msg
        clickableResource res =
            Input.button
                []
                { onPress = Just (SelectResource res)
                , label = text res
                }

        maxHeight : Int
        maxHeight =
            model.viewportSize.height - 146
    in
    el
        [ width fill
        , height (px maxHeight)
        , Background.color (rgb255 255 255 255)
        , centerX
        , centerY
        ]
    <|
        case model.graph of
            Nothing ->
                column
                    [ height fill
                    , width fill
                    , scrollbars
                    ]
                    (List.map clickableResource model.resources
                        ++ [ fileSelect ]
                    )

            Just graph ->
                column
                    [ height fill
                    , width fill
                    ]
                    [ graphControlToolbar
                    , html (Html.map GraphControl <| FG.drawGraph maxHeight graph)
                    ]


graphControlToolbar : Element Msg
graphControlToolbar =
    row
        [ width fill
        , Background.color (rgb255 0 0 0)
        , padding 5
        , spacing 10
        , Font.color (rgb255 255 255 255)
        ]
        [ Input.button
            [ htmlAttribute <| HA.title "Stop processing" ]
            { label = text "⏹"
            , onPress = Just StopGraph
            }
        , Input.button
            [ htmlAttribute <| HA.title "Start processing" ]
            { label = text "▶"
            , onPress = Just StartGraph
            }
        , Input.button
            [ htmlAttribute <| HA.title "Destroy graph" ]
            { label = text "✘"
            , onPress = Just DestroyGraph
            }
        ]


inputButton : String -> Msg -> Element Msg
inputButton buttonLabel onPress =
    html <|
        Html.button
            [ Html.Events.onClick onPress ]
            [ Html.text buttonLabel ]


statusBar : Status.Status -> Element Msg
statusBar status =
    let
        bg =
            case status.error of
                Nothing ->
                    rgb255 220 255 220

                Just _ ->
                    rgb255 255 50 50

        statusMessage =
            case status.error of
                Nothing ->
                    "OK"

                Just err ->
                    "ERROR: " ++ err
    in
    row
        [ width fill
        , alignBottom
        , Background.color bg
        , padding 10
        ]
        [ el [ alignLeft ] (text statusMessage) ]


decodeMessage : Json.Decoder FalconMessage
decodeMessage =
    let
        pickDecoder : String -> Json.Decoder FalconMessage
        pickDecoder msgType =
            case msgType of
                "log" ->
                    Json.field "message" decodeLogMessage

                "response" ->
                    Json.field "message" decodeResponseMessage

                "ack" ->
                    Json.map Ack (Json.field "message" Json.string)

                "Status" ->
                    decodeStatusMessage

                "ui" ->
                    decodeUiMessage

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


decodeStatusMessage : Json.Decoder FalconMessage
decodeStatusMessage =
    let
        decodeActor : Json.Decoder Status.Actor
        decodeActor =
            Json.string
                |> Json.andThen
                    (\actor ->
                        if actor == "Bridge" then
                            Json.succeed Status.Bridge

                        else if actor == "Falcon" then
                            Json.succeed Status.Falcon

                        else
                            Json.fail "Not a valid actor"
                    )
    in
    Json.map3 StatusMessage
        (Json.field "actor" decodeActor)
        (Json.field "connected" Json.bool)
        (Json.field "message" Json.string)


decodeUiMessage : Json.Decoder FalconMessage
decodeUiMessage =
    Json.map5 (\elem x y w h -> UiMessage elem ( x, y ) ( w, h ))
        (Json.field "element" Json.string)
        (Json.field "x" Json.float)
        (Json.field "y" Json.float)
        (Json.field "width" Json.float)
        (Json.field "height" Json.float)



-- MAIN PROGRAM


main : Program { width : Float, height : Float } Model Msg
main =
    Browser.document
        { init = init
        , view = view
        , update = update
        , subscriptions = always (FC.receiveMessage Recv)
        }
