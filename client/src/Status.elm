module Status exposing (Actor(..), Status, init, resetError, setError, update)


type FalconStatus
    = NoGraph
    | Constructing
    | Preparing
    | Ready
    | Starting
    | Processing
    | Stopping
    | Error


{-| The remote actors with which we communicate
-}
type Actor
    = Bridge
    | Falcon


type alias Status =
    { falconStatus : Maybe FalconStatus
    , bridgeStatus : Bool
    , error : Maybe String
    }


init : Status
init =
    { falconStatus = Nothing
    , bridgeStatus = False
    , error = Nothing
    }


setError : Status -> String -> Status
setError status message =
    { status | error = Just message }


resetError : Status -> Status
resetError status =
    { status | error = Nothing }


update : Status -> Actor -> Bool -> String -> Status
update status actor connected message =
    case actor of
        Bridge ->
            { status
                | bridgeStatus = connected
                , error =
                    if message == "" then
                        Nothing

                    else
                        Just message
            }

        Falcon ->
            if connected then
                { status | falconStatus = Just (fromString message) }

            else
                { status | falconStatus = Nothing }


fromString : String -> FalconStatus
fromString s =
    case s of
        "NOGRAPH" ->
            NoGraph

        "CONSTRUCTING" ->
            Constructing

        "PREPARING" ->
            Preparing

        "READY" ->
            Ready

        "STARTING" ->
            Starting

        "PROCESSING" ->
            Processing

        "STOPPING" ->
            Stopping

        _ ->
            Error
