module Main exposing (main)

import Browser
import Dict
import Element exposing (..)
import Element.Background as Background
import Element.Events as Event
import Element.Font as Font
import Element.Input as Input
import FalconControl as FC
import FalconGraph as FG exposing (GraphStatus(..))
import File exposing (File)
import File.Download as Download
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
    | Ack (List String)
    | StatusMessage Status.Actor Bool String
    | UiMessage String ( Float, Float ) ( Float, Float )


type Connection
    = NotConnected String
    | Connecting String
    | Connected String


type alias Window =
    { displayed : Bool
    , width : Int
    , height : Int
    }


type UserInterface
    = GraphArea
    | PlotArea
    | LogArea


type alias Model =
    { status : Status.Status
    , falcon : Connection
    , graph : Maybe FG.FalconGraph
    , log : List LogEntry
    , resources : List String
    , viewportSize : { width : Int, height : Int }
    , graphArea : Window
    , plotArea : Window
    , logArea : Window
    , plotPaused : Bool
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
    | SaveGraph
    | ResetGraphView
    | ToggleDisplay UserInterface
    | PausePlot String
    | RefreshPlot String


init : { width : Float, height : Float } -> ( Model, Cmd Msg )
init viewport =
    case windowWidth viewport.width ( True, True, True ) of
        ( graphW, plotW, logW ) ->
            ( { status = Status.init
              , falcon = NotConnected ""
              , graph = Nothing
              , log = []
              , resources = []
              , viewportSize = { width = truncate viewport.width, height = truncate viewport.height }
              , graphArea = Window True graphW (windowHeight viewport.height)
              , plotArea = Window True plotW (windowHeight viewport.height)
              , logArea = Window True logW (windowHeight viewport.height)
              , plotPaused = False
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

        SaveGraph ->
            let
                data : String
                data =
                    Maybe.map FG.saveGraph model.graph
                        |> Maybe.withDefault ""
            in
            ( model, Download.string "graph.yaml" "application/yaml" data )

        ResetGraphView ->
            ( { model | graph = Maybe.map FG.reset model.graph }, Cmd.none )

        ToggleDisplay window ->
            case updateWindowDisplay model window of
                [ graphWindow, plotWindow, logWindow ] ->
                    ( { model
                        | graphArea = graphWindow
                        , plotArea = plotWindow
                        , logArea = logWindow
                      }
                    , Cmd.none
                    )

                _ ->
                    ( model, Cmd.none )

        PausePlot plot ->
            ( { model | plotPaused = not model.plotPaused }, FC.pausePlot plot )

        RefreshPlot plot ->
            ( model, FC.refreshPlot plot )


updateWindowDisplay : Model -> UserInterface -> List Window
updateWindowDisplay model window =
    let
        graphD =
            model.graphArea.displayed

        plotD =
            model.plotArea.displayed

        logD =
            model.logArea.displayed

        zip : ( a, a, a ) -> ( b, b, b ) -> ( c, c, c ) -> List ( a, b, c )
        zip ( a1, a2, a3 ) ( b1, b2, b3 ) ( c1, c2, c3 ) =
            [ ( a1, b1, c1 ), ( a2, b2, c2 ), ( a3, b3, c3 ) ]

        displayed =
            case window of
                GraphArea ->
                    ( not graphD, plotD, logD )

                PlotArea ->
                    ( graphD, not plotD, logD )

                LogArea ->
                    ( graphD, plotD, not logD )

        wh =
            windowHeight (toFloat model.viewportSize.height)
    in
    zip displayed (windowWidth (toFloat model.viewportSize.width) displayed) ( wh, wh, wh )
        |> List.map (\( s, w, h ) -> Window s w h)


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

        Ok (Ack [ "connected", addr ]) ->
            ( { model
                | status = Status.update model.status Status.Falcon True ""
                , falcon = Connected addr
              }
            , FC.status
            )

        Ok (Ack [ "disconnected" ]) ->
            ( { model
                | status = Status.update model.status Status.Falcon False ""
                , falcon = disconnect model.falcon
              }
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
            let
                displayed : ( Bool, Bool, Bool )
                displayed =
                    ( model.graphArea.displayed, model.plotArea.displayed, model.logArea.displayed )
            in
            case windowWidth w displayed of
                ( graphW, plotW, logW ) ->
                    ( { model
                        | viewportSize = { width = truncate w, height = truncate h }
                        , graphArea = { displayed = model.graphArea.displayed, width = graphW, height = model.graphArea.height }
                        , plotArea = { displayed = model.plotArea.displayed, width = plotW, height = model.plotArea.height }
                        , logArea = { displayed = model.logArea.displayed, width = logW, height = model.logArea.height }
                        , graph = Maybe.map (FG.resize (toFloat plotW) (toFloat model.plotArea.height - 30)) model.graph
                      }
                    , Cmd.none
                    )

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
        ( [ "info" ], [ info ] ) ->
            case FG.status info of
                NOGRAPH ->
                    ( model, FC.resources )

                GRAPHERROR ->
                    ( { model | status = Status.update model.status Status.Falcon True "Falcon is in an error state." }
                    , Cmd.none
                    )

                _ ->
                    ( model, FC.graphDefinition )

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
                    ( { model | graph = Nothing }, FC.resources )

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


windowWidth : Float -> ( Bool, Bool, Bool ) -> ( Int, Int, Int )
windowWidth viewportWidth windows =
    let
        displayed : Float
        displayed =
            case windows of
                ( g, p, l ) ->
                    List.filter identity [ g, p, l ]
                        |> List.length
                        |> toFloat

        width : Bool -> Int
        width window =
            if window then
                floor ((viewportWidth - (60 + (3 - displayed) * 20)) / displayed)

            else
                15
    in
    case windows of
        ( g, p, l ) ->
            ( width g, width p, width l )


windowHeight : Float -> Int
windowHeight viewportHeight =
    truncate (viewportHeight - 140)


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


connectionStatusInput : Connection -> Element Msg
connectionStatusInput connection =
    case connection of
        NotConnected _ ->
            row
                []
                []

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
    in
    row
        [ spacing 20 ]
        [ connectionStatusInput model.falcon
        , column
            []
            [ el [ bridgeColour ] (text "Bridge")
            , el [ serverColour ] (text "Server")
            ]
        ]


addressInput : String -> Element Msg
addressInput addr =
    let
        label : Input.Label Msg
        label =
            Input.labelLeft
                [ Font.color (rgb255 0 0 0) ]
                (text "Falcon Connection:")
    in
    row
        [ centerX
        , centerY
        , spacing 20
        ]
        [ Input.text
            []
            { label = label
            , onChange = ChangeServerInput
            , placeholder = Just (Input.placeholder [] (text "localhost"))
            , text = addr
            }
        , Input.button
            [ Input.focusedOnLoad
            , htmlAttribute <| HA.title "Connect to Falcon"
            ]
            { onPress = Just Connect
            , label = text "▶"
            }
        ]


mainApp : Model -> Element Msg
mainApp model =
    case model.falcon of
        NotConnected addr ->
            el
                [ Background.color (rgb255 200 200 200)
                , width fill
                , height fill
                ]
                (addressInput addr)

        _ ->
            row
                [ width (maximum model.viewportSize.width fill)
                , height (maximum (model.viewportSize.height - 120) fill)
                , alignTop
                , Background.color (rgb255 200 200 200)
                , padding 10
                , spacing 20
                ]
                [ displayResource model
                , mainPlot model
                , logArea Time.utc model
                ]


fileSelect : Element Msg
fileSelect =
    el [ centerX, centerY ] <|
        inputButton "Load graph from file" YamlRequested


mainPlot : Model -> Element Msg
mainPlot model =
    let
        buttonText : String
        buttonText =
            case model.plotPaused of
                True ->
                    "▶"

                False ->
                    "⏸"

        tooltipText : String
        tooltipText =
            case model.plotPaused of
                True ->
                    "Unpause plotting"

                False ->
                    "Pause plotting"
    in
    column
        [ width (px model.plotArea.width)
        , height (px model.plotArea.height)
        , Background.color (rgb255 255 255 255)
        ]
        [ row
            [ width fill
            , height (px 30)
            , Background.color (rgb255 0 0 0)
            , Font.color (rgb255 255 255 255)
            , spacing 20
            , padding 5
            ]
            [ Input.button
                [ centerX
                , centerY
                , htmlAttribute <| HA.title tooltipText
                ]
                { label = text buttonText, onPress = Just (PausePlot "main") }
            , Input.button
                [ centerX
                , centerY
                , htmlAttribute <| HA.title "Refresh plot"
                ]
                { label = text "🔁", onPress = Just (RefreshPlot "main") }
            ]
        , html <|
            Html.node "event-plot"
                [ HA.attribute "name" "main"
                , HA.style "width" "100%"
                , HA.style "height" "100%"
                ]
                []
        ]


logArea : Time.Zone -> Model -> Element Msg
logArea timeZone model =
    row
        [ width (px model.logArea.width)
        , height (px model.logArea.height)
        , Background.color (rgb255 255 255 255)
        ]
        ([ column
            [ width (px 15)
            , height fill
            , Background.color (rgb255 0 0 0)
            , Font.color (rgb255 255 255 255)
            , Font.size 12
            , mouseOver [ Background.color (rgb255 30 30 30) ]
            , Event.onClick (ToggleDisplay LogArea)
            ]
            [ el
                [ centerX
                , centerY
                , htmlAttribute (HA.style "pointer-events" "none")
                ]
                (if model.logArea.displayed then
                    text "▶"

                 else
                    text "◀"
                )
            ]
         ]
            ++ (if model.logArea.displayed then
                    [ column
                        [ alignTop
                        , height fill
                        , width fill
                        , scrollbars
                        ]
                        [ text <|
                            String.join
                                "\n"
                                (List.map (logEntryToString timeZone) model.log)
                        ]
                    ]

                else
                    []
               )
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
                [ Font.color (rgb255 0 0 255)
                , mouseOver [ Font.color (rgb255 90 90 100) ]
                ]
                { onPress = Just (SelectResource res)
                , label = text res
                }
    in
    row
        [ width (px model.graphArea.width)
        , height (px model.graphArea.height)
        , Background.color (rgb255 255 255 255)
        ]
        ((if model.graphArea.displayed then
            [ el
                [ width (px (model.graphArea.width - 15))
                , height fill
                , if model.graph == Nothing then
                    padding 20

                  else
                    padding 0
                ]
                (case model.graph of
                    Nothing ->
                        column
                            [ height fill
                            , width fill
                            , scrollbars
                            , spacing 5
                            , Font.color (rgb255 0 0 255)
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
                            , html
                                (Html.map GraphControl <|
                                    FG.drawGraph model.graphArea.height graph
                                )
                            ]
                )
            ]

          else
            []
         )
            ++ [ column
                    [ width (px 15)
                    , height fill
                    , Background.color (rgb255 0 0 0)
                    , Font.color (rgb255 255 255 255)
                    , Font.size 12
                    , mouseOver [ Background.color (rgb255 30 30 30) ]
                    , Event.onClick (ToggleDisplay GraphArea)
                    ]
                    [ el
                        [ centerX
                        , centerY
                        , htmlAttribute (HA.style "pointer-events" "none")
                        ]
                        (if model.graphArea.displayed then
                            text "◀"

                         else
                            text "▶"
                        )
                    ]
               ]
        )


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
        , Input.button
            [ htmlAttribute <| HA.title "Reset view" ]
            { label = text "↺"
            , onPress = Just ResetGraphView
            }
        , Input.button
            [ htmlAttribute <| HA.title "Save graph to file" ]
            { label = text "💾"
            , onPress = Just SaveGraph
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
                    Json.map Ack (Json.field "message" (Json.list Json.string))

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
