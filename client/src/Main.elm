port module Main exposing (..)

import Browser
import Browser.Events
import Dict
import Element exposing (..)
import Element.Background as Background
import Element.Font as Font
import Element.Input exposing (button)
import FalconGraph as FG
import File exposing (File)
import File.Select as Select
import Html exposing (Html)
import Html.Attributes
import Html.Events
import Html.Events.Extra.Mouse as Mouse
import Json.Decode as Json
import Json.Encode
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
      --    | Event (Array RippleEvent)
    | Response ( List String, List String )
    | StatusMessage Status.Actor Bool String


type alias Model =
    { status : Status.Status
    , graph : Maybe FG.FalconGraph
    , log : List LogEntry
    }


init : () -> ( Model, Cmd Msg )
init _ =
    ( { status = Status.init
      , graph = Nothing
      , log = []
      }
    , Cmd.none
    )


type FalconControl
    = FalconStart
    | FalconStop


type Msg
    = YamlRequested
    | YamlSelected File
    | YamlLoaded String
    | Recv Json.Value
    | GraphControl FG.GraphMsg
    | Control FalconControl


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
            case FG.loadGraph content of
                Ok data ->
                    ( { model
                        | graph = Just data
                        , status = Status.resetError model.status
                      }
                    , Cmd.none
                    )

                Err err ->
                    ( { model
                        | status =
                            Status.setError model.status err
                      }
                    , Cmd.none
                    )

        Recv data ->
            ( nativeReceive model data, Cmd.none )

        GraphControl graphMsg ->
            ( { model | graph = Maybe.map (FG.update graphMsg) model.graph }
            , Cmd.none
            )

        Control control ->
            ( model, controlServer control )


nativeReceive : Model -> Json.Value -> Model
nativeReceive model data =
    case Json.decodeValue decodeMessage data of
        Ok (Log log) ->
            { model | log = log :: model.log }

        -- Ok (Event events) ->
        --     { model | events = Array.append model.events events }
        Ok (Response response) ->
            fromResponse model response

        Ok (StatusMessage actor connected message) ->
            { model
                | status = Status.update model.status actor connected message
            }

        Err err ->
            { model
                | status = Status.setError model.status <| Json.errorToString err
            }


fromResponse : Model -> ( List String, List String ) -> Model
fromResponse model response =
    case response of
        ( [ "graph", "state" ], [ status ] ) ->
            { model | status = Status.update model.status Status.Falcon True status }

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
        [ el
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
        [ displayYAML model
        , mainPlot
        , logArea Time.utc model.log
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
                    [ graphControlToolbar
                    , html (Html.map GraphControl <| FG.drawGraph graph)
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
        [ button
            []
            { label = text "⏹"
            , onPress = Nothing -- Just (Control FalconStop)
            }
        , button
            []
            { label = text "▶"
            , onPress = Nothing -- Just (Control FalconStart)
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
                "Log" ->
                    Json.field "message" decodeLogMessage

                "Response" ->
                    decodeResponseMessage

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
-- decodeEventsMessage : Json.Decoder FalconMessage
-- decodeEventsMessage =
--     Json.field "Events" <|
--         Json.map Event
--             (Json.array
--                 (Json.map3 RippleEvent
--                     (Json.field "timestamp" Json.int)
--                     (Json.field "signal" Json.float)
--                     (Json.field "threshold" Json.float)
--                 )
--             )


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



-- SUBSCRIPTIONS AND PORTS


port sendMessage : Json.Encode.Value -> Cmd msg


port messageReceiver : (Json.Value -> msg) -> Sub msg


subscriptions : Model -> Sub Msg
subscriptions model =
    let
        -- TODO: This is bad!
        hackFix ( x, y ) =
            ( x - 10, y - 140 )
    in
    case model.graph of
        Nothing ->
            messageReceiver Recv

        Just _ ->
            Sub.batch
                [ Browser.Events.onMouseMove
                    (Json.map (.clientPos >> hackFix >> FG.drag >> GraphControl) Mouse.eventDecoder)
                , Browser.Events.onMouseUp
                    (Json.map (.clientPos >> hackFix >> FG.dragEnd >> GraphControl) Mouse.eventDecoder)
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
