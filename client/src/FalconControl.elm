port module FalconControl exposing
    ( build
    , clearPlot
    , connect
    , destroy
    , disconnect
    , getGraph
    , graphDefinition
    , pausePlot
    , receiveMessage
    , resetPlot
    , resources
    , start
    , status
    , stop
    , update
    )

import Json.Decode as Decode
import Json.Encode as Encode


type Message
    = Control ControlMethod
    | Request (List String)


type ControlMethod
    = Connect String
    | Disconnect
    | Terminate


showCategory : Message -> String
showCategory m =
    case m of
        Control _ ->
            "control"

        Request _ ->
            "falcon"


message : Message -> Encode.Value
message m =
    let
        encodeControl : ControlMethod -> Encode.Value
        encodeControl method =
            case method of
                Connect addr ->
                    Encode.object
                        [ ( "method", Encode.string "connect" )
                        , ( "args", Encode.string addr )
                        ]

                Disconnect ->
                    Encode.object
                        [ ( "method", Encode.string "disconnect" ) ]

                Terminate ->
                    Encode.object
                        [ ( "method", Encode.string "terminate" ) ]

        argEncoder : Encode.Value
        argEncoder =
            case m of
                Control args ->
                    encodeControl args

                Request args ->
                    Encode.list Encode.string args
    in
    Encode.object
        [ ( "category", Encode.string (showCategory m) )
        , ( "args", argEncoder )
        ]


build : String -> Cmd msg
build graph =
    sendMessage <|
        message (Request [ "graph", "build", graph ])


connect : String -> Cmd msg
connect addrs =
    sendMessage <|
        message (Control (Connect addrs))


disconnect : Cmd msg
disconnect =
    sendMessage <|
        message (Control Disconnect)


resources : Cmd msg
resources =
    sendMessage <|
        message (Request [ "resources", "list", "graphs" ])


getGraph : String -> Cmd msg
getGraph uri =
    sendMessage <|
        message (Request [ "resources", "graphs", uri ])


start : Cmd msg
start =
    sendMessage <|
        message (Request [ "graph", "start" ])


stop : Cmd msg
stop =
    sendMessage <|
        message (Request [ "graph", "stop" ])


status : Cmd msg
status =
    sendMessage <|
        message (Request [ "info" ])


destroy : Cmd msg
destroy =
    sendMessage <|
        message (Request [ "graph", "destroy" ])


graphDefinition : Cmd msg
graphDefinition =
    sendMessage <|
        message (Request [ "graph", "yaml" ])


update : String -> Cmd msg
update node =
    sendMessage <|
        message (Request [ "graph", "update", node ])


pausePlot : String -> Cmd msg
pausePlot plot =
    sendMessage <|
        Encode.list Encode.string [ "plot", "pause", plot ]


clearPlot : String -> Cmd msg
clearPlot plot =
    sendMessage <|
        Encode.list Encode.string [ "plot", "clear", plot ]


resetPlot : String -> Cmd msg
resetPlot plot =
    sendMessage <|
        Encode.list Encode.string [ "plot", "reset", plot ]



-- PORTS


port sendMessage : Encode.Value -> Cmd msg


port receiveMessage : (Decode.Value -> msg) -> Sub msg
