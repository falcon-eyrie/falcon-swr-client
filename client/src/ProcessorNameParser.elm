module ProcessorNameParser exposing (..)

import FalconProcessor exposing (FalconConnector, FalconPort, FalconProcessor)
import List.Extra as ListE
import Parser
    exposing
        ( (|.)
        , (|=)
        , Parser
        , Step(..)
        , andThen
        , chompWhile
        , end
        , getChompedString
        , int
        , loop
        , map
        , oneOf
        , problem
        , run
        , spaces
        , succeed
        , symbol
        )
import Set


parseProcessor : String -> List FalconProcessor
parseProcessor input =
    case run processorParser input of
        Ok processors ->
            [ processors ]

        Err _ ->
            []


parseConnector : String -> List FalconConnector
parseConnector input =
    case run connectorParser input of
        Ok connector ->
            connector

        Err _ ->
            []


parseRangeNotation : String -> Parser (List (Maybe String))
parseRangeNotation name =
    oneOf
        [ succeed (List.map (\n -> Just (name ++ String.fromInt n)))
            |. symbol "("
            |. spaces
            |= loop [] rangeHelp
        , succeed [ Just name ]
        ]


rangeHelp : List Int -> Parser (Step (List Int) (List Int))
rangeHelp chunks =
    let
        contRange to =
            let
                from =
                    Maybe.withDefault to (List.head chunks)
            in
            Loop (List.append (List.reverse <| List.range (from + 1) to) chunks)
    in
    oneOf
        [ succeed (Done <| Set.toList <| Set.fromList chunks)
            |. symbol ")"
        , succeed (Loop chunks)
            |. symbol ","
        , succeed contRange
            |. symbol "-"
            |. spaces
            |= int
        , succeed (\val -> Loop (val :: chunks))
            |= int
        , succeed (Loop chunks)
            |. spaces
        ]



-- e.g. "processor.port.slot"


processorParser : Parser FalconProcessor
processorParser =
    succeed FalconProcessor
        |= succeed ""
        |= succeed ""
        |= succeed ""


type ConnectorPart
    = Processor String
    | Port (List (Maybe String))
    | Slot (List (Maybe String))


sortConnectorParts : List ConnectorPart -> List ConnectorPart
sortConnectorParts =
    let
        comparator : ConnectorPart -> Int
        comparator c =
            case c of
                Processor _ ->
                    0

                Port _ ->
                    1

                Slot _ ->
                    2
    in
    List.sortBy comparator


makeConnector : String -> ( Maybe String, Maybe String ) -> FalconConnector
makeConnector proc ( prt, slt ) =
    case prt of
        Nothing ->
            FalconConnector proc Nothing

        Just name ->
            FalconConnector proc (Just { name = name, slot = slt })


makeConnectors : ConnectorPart -> ConnectorPart -> ConnectorPart -> List FalconConnector
makeConnectors a b c =
    case sortConnectorParts [ a, b, c ] of
        (Processor proc) :: (Port ports) :: (Slot slots) :: [] ->
            List.map (makeConnector proc) <| ListE.lift2 Tuple.pair ports slots

        _ ->
            []


procParser : Parser ConnectorPart
procParser =
    succeed Processor
        |. symbol ".f:"
        |= parsePart


portParser : Parser ConnectorPart
portParser =
    succeed Port
        |. symbol ".p:"
        |= (parsePart |> andThen parseRangeNotation)


slotParser : Parser ConnectorPart
slotParser =
    succeed Slot
        |. symbol ".s:"
        |= (parsePart |> andThen parseRangeNotation)


connectorParser : Parser (List FalconConnector)
connectorParser =
    succeed makeConnectors
        |= oneOf
            [ succeed Processor
                |. symbol "f:"
                |= parsePart
            , succeed Port
                |. symbol "p:"
                |= (parsePart |> andThen parseRangeNotation)
            , succeed Slot
                |. symbol "s:"
                |= (parsePart |> andThen parseRangeNotation)
            , succeed Processor
                |= parsePart
            ]
        |= oneOf
            [ procParser
            , portParser
            , slotParser
            , succeed Port
                |. symbol "."
                |= (parsePart |> andThen parseRangeNotation)
            , succeed (Port [ Nothing ])
            ]
        |= oneOf
            [ procParser
            , portParser
            , slotParser
            , succeed Slot
                |. symbol "."
                |= (parsePart |> andThen parseRangeNotation)
            , succeed (Slot [ Nothing ])
            ]
        |. end


parsePart : Parser String
parsePart =
    let
        nonempty : String -> Parser String
        nonempty s =
            if String.isEmpty s then
                problem "Name cannot be empty"

            else
                succeed s
    in
    chompWhile Char.isAlphaNum
        |> getChompedString
        |> andThen nonempty


saveConnector : FalconConnector -> String
saveConnector ctor =
    let
        processor : String
        processor =
            "f:" ++ ctor.processor

        savePort : FalconPort -> String
        savePort prt =
            "p:" ++ prt.name
    in
    case ctor.prt of
        Nothing ->
            processor

        Just prt ->
            case prt.slot of
                Nothing ->
                    String.join "." [ savePort prt, processor ]

                Just slotName ->
                    String.join "." [ "s:" ++ slotName, savePort prt, processor ]
