module LogView exposing (Log, LogMessage, Msg(..), decode, init, update, view)

import AssocList as Dict exposing (Dict)
import Colors.Opaque as C
import Element exposing (..)
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Element.Input as Input
import Json.Decode as Json
import Time exposing (toHour, toMinute, toSecond)


type LogLevel
    = DEBUG
    | INFO
    | STATE
    | EVENT
    | UPDATE
    | WARNING
    | ERROR
    | FATAL


type alias LogMessage =
    { level : LogLevel
    , time : Time.Posix
    , message : String
    }


type alias Log =
    { filter : List LogLevel
    , timezone : Time.Zone
    , messages : List LogMessage
    }


type alias LogColour =
    { foreground : Color
    , background : Color
    }


type Msg
    = NewLogMessage LogMessage
    | LogFilterToggle LogLevel


decode : Json.Decoder LogMessage
decode =
    let
        toLogLevel : String -> LogLevel
        toLogLevel ll =
            case ll of
                "DEBUG" ->
                    DEBUG

                "INFO" ->
                    INFO

                "STATE" ->
                    STATE

                "EVENT" ->
                    EVENT

                "UPDATE" ->
                    UPDATE

                "WARNING" ->
                    WARNING

                "ERROR" ->
                    ERROR

                "FATAL" ->
                    FATAL

                _ ->
                    ERROR
    in
    Json.map3 LogMessage
        (Json.field "level" Json.string |> Json.map toLogLevel)
        (Json.field "timestamp" Json.int |> Json.map Time.millisToPosix)
        (Json.field "message" Json.string)


init : Time.Zone -> Log
init tz =
    Log [ DEBUG, INFO, STATE, EVENT, UPDATE, WARNING, ERROR, FATAL ] tz []


update : Msg -> Log -> Log
update msg log =
    case msg of
        NewLogMessage message ->
            { log | messages = message :: log.messages }

        LogFilterToggle filter ->
            if List.member filter log.filter then
                { log | filter = List.filter (\v -> v /= filter) log.filter }

            else
                { log | filter = filter :: log.filter }


logfilter : List LogLevel -> Element Msg
logfilter filters =
    let
        allFilters : List LogLevel
        allFilters =
            [ DEBUG, INFO, STATE, EVENT, UPDATE, WARNING, ERROR, FATAL ]
    in
    wrappedRow
        [ width fill ]
        (List.map
            (\l ->
                Input.checkbox
                    []
                    { onChange = always (LogFilterToggle l)
                    , icon = Input.defaultCheckbox
                    , checked = List.member l filters
                    , label = Input.labelRight [] (text (showLogLevel l))
                    }
            )
            allFilters
        )


view : Log -> Element Msg
view log =
    column
        [ height fill
        , width fill
        ]
        [ logfilter log.filter
        , table
            [ alignTop
            , height fill
            , width fill
            , scrollbars
            , spacingXY 15 3
            ]
            { data = log.messages |> List.filter (\m -> List.member m.level log.filter)
            , columns =
                [ { header = el [ Font.bold ] (text "Level")
                  , width = fill
                  , view = labelWidget
                  }
                , { header = el [ Font.bold ] (text "Time")
                  , width = fill
                  , view = timeWidget log.timezone
                  }
                , { header = el [ Font.bold ] (text "Message")
                  , width = fill
                  , view =
                        \msg -> text msg.message
                  }
                ]
            }
        ]


colours : Dict LogLevel LogColour
colours =
    Dict.fromList
        [ ( DEBUG, LogColour C.grey C.white )
        , ( INFO, LogColour C.black C.white )
        , ( STATE, LogColour C.blue C.white )
        , ( EVENT, LogColour C.maroon C.white )
        , ( UPDATE, LogColour C.green C.white )
        , ( WARNING, LogColour C.orange C.white )
        , ( ERROR, LogColour C.red C.white )
        , ( FATAL, LogColour C.red C.yellow )
        ]


showLogLevel : LogLevel -> String
showLogLevel ll =
    case ll of
        DEBUG ->
            "DEBUG"

        INFO ->
            "INFO"

        STATE ->
            "STATE"

        EVENT ->
            "EVENT"

        UPDATE ->
            "UPDATE"

        WARNING ->
            "WARNING"

        ERROR ->
            "ERROR"

        FATAL ->
            "FATAL"



-- https://jsfiddle.net/q31mb08L/2/


labelWidget : LogMessage -> Element msg
labelWidget msg =
    let
        bg : Color
        bg =
            Dict.get msg.level colours
                |> Maybe.map .background
                |> Maybe.withDefault C.white

        fg : Color
        fg =
            Dict.get msg.level colours
                |> Maybe.map .foreground
                |> Maybe.withDefault C.black
    in
    el
        [ Background.color bg
        , Border.color fg
        , Border.width 3
        , Border.solid
        , Border.rounded 5
        , Font.color fg
        , Font.family [ Font.sansSerif ]
        ]
        (el [ centerX, centerY ] (text <| showLogLevel msg.level))


timeWidget : Time.Zone -> LogMessage -> Element msg
timeWidget tz msg =
    text
        (String.fromInt (toHour tz msg.time)
            ++ ":"
            ++ (String.padLeft 2 '0' <| String.fromInt (toMinute tz msg.time))
            ++ ":"
            ++ (String.padLeft 2 '0' <| String.fromInt (toSecond tz msg.time))
        )
