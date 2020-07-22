port module Main exposing (..)

import Browser
import Dict exposing (Dict)
import Element exposing (..)
import Element.Background as Background
import Element.Font as Font
import Element.Input exposing (button, labelAbove, multiline)
import File exposing (File)
import File.Select as Select
import Html
import Html.Events
import Json.Decode as Json
import LineChart
import Task
import Time
import Tuple exposing (first)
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
    , falcon : Dict String Yaml.Value
    , log : List LogEntry
    }


init : () -> ( Model, Cmd Msg )
init _ =
    ( { menu = False
      , status = AppOk
      , events = []
      , falcon = Dict.empty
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
                    ( { model | falcon = data }, Cmd.none )

                Err err ->
                    case err of
                        Yaml.Parsing result ->
                            ( { model | status = AppError ("Parsing: " ++ result) }, Cmd.none )

                        Yaml.Decoding result ->
                            ( { model | status = AppError ("Decoding: " ++ result) }, Cmd.none )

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
            , displayYAML model.falcon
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
        , fileSelect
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


displayYAML : Dict String Yaml.Value -> Element Msg
displayYAML yaml =
    el
        [ width <| fillPortion 2
        , height <| maximum 800 fill
        , Background.color (rgb255 150 150 150)
        ]
    <|
        case Dict.toList yaml of
            [] ->
                fileSelect

            values ->
                multiline
                    [ height <| maximum 800 fill ]
                    { onChange = \_ -> Noop
                    , text = String.join ", " (List.map first values)
                    , placeholder = Nothing
                    , label = labelAbove [] (text "YAML")
                    , spellcheck = False
                    }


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


type alias FalconProcessor =
    { name : String
    , rest : String
    }


decodeFalcon : Yaml.Decoder (Dict String Yaml.Value)
decodeFalcon =
    Yaml.field "processors" <|
        Yaml.dict Yaml.value


pairsToProcessors : List ( String, String ) -> List FalconProcessor
pairsToProcessors processors =
    List.map (\( name, rest ) -> { name = name, rest = rest }) processors



-- decodeProcessor : Yaml.Decoder FalconProcessor
-- decodeProcessor =
--     Yaml.succeed { name = "", rest = "" }
-- Message decoder
-- Example:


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
