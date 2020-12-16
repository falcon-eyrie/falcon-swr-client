module FalconProcessor exposing (FalconConnector, FalconProcessor)


type alias FalconProcessor =
    { name : String
    , class : String
    , ports : String
    }


type alias FalconConnector =
    { processor : String
    , prt :
        Maybe
            { name : String
            , slot : Maybe String
            }
    }
