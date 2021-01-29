port module FalconControl exposing (connect, disconnect, getGraph, receiveMessage, resources)

import FalconGraph exposing (FalconGraph)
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
        message (Request [ "resources", "list" ])


getGraph : String -> Cmd msg
getGraph uri =
    sendMessage <|
        message (Request [ "resources", "graphs", uri ])



-- PORTS


port sendMessage : Encode.Value -> Cmd msg


port receiveMessage : (Decode.Value -> msg) -> Sub msg
