port module FalconControl exposing (connect, receiveMessage, resources)

import FalconGraph exposing (FalconGraph)
import Json.Decode as Decode
import Json.Encode as Encode


type Category
    = Control
    | Falcon


type alias Message =
    { category : Category
    , args : List String
    }


showCategory : Category -> String
showCategory c =
    case c of
        Control ->
            "Control"

        Falcon ->
            "Falcon"


message : Message -> Encode.Value
message m =
    Encode.object
        [ ( "category", Encode.string (showCategory m.category) )
        , ( "args", Encode.list Encode.string m.args )
        ]


connect : String -> Cmd msg
connect addrs =
    sendMessage <|
        message (Message Control [ addrs ])


resources : Cmd msg
resources =
    sendMessage <|
        message (Message Falcon [ "resources", "list" ])



-- PORTS


port sendMessage : Encode.Value -> Cmd msg


port receiveMessage : (Decode.Value -> msg) -> Sub msg
