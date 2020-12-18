module FalconProcessor exposing
    ( FalconProcessor, FalconPort, FalconConnector
    , parseConnector, saveConnector
    , parseProcessor
    )

{-| Represent vertices and edges in a Falcon processing graph.

  - FalconProcessor as vertices, and
  - pairs of FalconConnection as edges

Unfortunately processor classes cannot be typed properly because
classes aren't constrained. Therefore they're represented as a
String for now.

This module also implements parsing of special-purpose notation
in Falcon graphs including the connections section.

@docs FalconProcessor, FalconPort, FalconConnector


# Special notation parsing

@docs parseConnector, saveConnector

-}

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


{-| A node in a Falcon processing graph.
-}
type alias FalconProcessor =
    { name : String -- unique name of a processor
    , class : String -- class name of a processor
    , ports : List FalconPort -- edges connect to these
    }


{-| A place for edges to connect to in a Falcon processing graph.
-}
type alias FalconPort =
    { name : String -- name of a port
    , slot : Maybe String -- a slot cannot be named unless a port is named
    }


{-| One end of an edge in a Falcon processing graph.
-}
type alias FalconConnector =
    { processor : String
    , prt : Maybe FalconPort -- a port does not need to be named
    }



-- SPECIAL NOTATION PARSING


{-| A helper type for parsing the special notation
-}
type ConnectorPart
    = Processor String
    | Port (List (Maybe String))
    | Slot (List (Maybe String))


{-| Parse an element of the "connections" section in a Falcon
processing graph description.

An example of a connection might be:

"processor1.port1.slot1=processor2.port2.slot2"
You can parse this with:

    parseConnector "processor1.port1.slot1"
    --> [{ processor = "processor1", prt = Just { name = "port1", slot = Just "slot1" } }]

A list is returned because a single connection endpoint written in
the special notation can "expand" out to multiple connections in the
graph. See: <https://falcon-core.readthedocs.io/en/latest/manual/graphs.html#data-stream-connections-between-processors>

-}
parseConnector : String -> List FalconConnector
parseConnector input =
    case run connectorParser input of
        Ok connector ->
            connector

        Err _ ->
            []


{-| Write the special notation for "connections"
-}
saveConnector : FalconConnector -> String
saveConnector connector =
    let
        processor : String
        processor =
            "f:" ++ connector.processor

        savePort : FalconPort -> String
        savePort prt =
            "p:" ++ prt.name
    in
    case connector.prt of
        Nothing ->
            processor

        Just prt ->
            case prt.slot of
                Nothing ->
                    String.join "." [ savePort prt, processor ]

                Just slotName ->
                    String.join "." [ "s:" ++ slotName, savePort prt, processor ]


parseProcessor : String -> List String
parseProcessor name =
    case run (extractPart |> andThen parseRangeNotation) name of
        Ok names ->
            List.filterMap identity names

        Err _ ->
            []



-- HELPERS


{-| Parser for connection endpoints.

There are 2 alternative syntaxes and a "range" syntax that
we need to be able to handle. Also, the "parts" of a connector
can occur in any order. Finally, multiple port parts and
multiple slot parts can be specified in a single connection
description using a embedded special notation. So multiple
connectors can be emitted from a single description.

-}
connectorParser : Parser (List FalconConnector)
connectorParser =
    let
        procParser : Parser ConnectorPart
        procParser =
            succeed Processor
                |. symbol ".f:"
                |= extractPart

        portParser : Parser ConnectorPart
        portParser =
            succeed Port
                |. symbol ".p:"
                |= (extractPart |> andThen parseRangeNotation)

        slotParser : Parser ConnectorPart
        slotParser =
            succeed Slot
                |. symbol ".s:"
                |= (extractPart |> andThen parseRangeNotation)
    in
    succeed makeConnectors
        |= oneOf
            [ succeed Processor
                |. symbol "f:"
                |= extractPart
            , succeed Port
                |. symbol "p:"
                |= (extractPart |> andThen parseRangeNotation)
            , succeed Slot
                |. symbol "s:"
                |= (extractPart |> andThen parseRangeNotation)
            , succeed Processor
                |= extractPart
            ]
        |= oneOf
            [ procParser
            , portParser
            , slotParser
            , succeed Port
                |. symbol "."
                |= (extractPart |> andThen parseRangeNotation)
            , succeed (Port [ Nothing ])
            ]
        |= oneOf
            [ procParser
            , portParser
            , slotParser
            , succeed Slot
                |. symbol "."
                |= (extractPart |> andThen parseRangeNotation)
            , succeed (Slot [ Nothing ])
            ]
        |. end


makeConnectors : ConnectorPart -> ConnectorPart -> ConnectorPart -> List FalconConnector
makeConnectors a b c =
    let
        comparator : ConnectorPart -> Int
        comparator cp =
            case cp of
                Processor _ ->
                    0

                Port _ ->
                    1

                Slot _ ->
                    2

        sortConnectorParts : List ConnectorPart -> List ConnectorPart
        sortConnectorParts =
            List.sortBy comparator
    in
    case sortConnectorParts [ a, b, c ] of
        (Processor proc) :: (Port ports) :: (Slot slots) :: [] ->
            List.map (makeConnector proc) <| ListE.lift2 Tuple.pair ports slots

        _ ->
            []


makeConnector : String -> ( Maybe String, Maybe String ) -> FalconConnector
makeConnector proc ( prt, slt ) =
    case prt of
        Nothing ->
            FalconConnector proc Nothing

        Just name ->
            FalconConnector proc (Just { name = name, slot = slt })


{-| Extract a "part" from the special notation.

A "part" is delimited by ".", as in e.g. "processor.port.slot".
The "parts" on this string are:

  - "processor"
  - "port"
  - "slot"

Valid characters in a "part" are strictly alphanumeric.

-}
extractPart : Parser String
extractPart =
    let
        nonempty : String -> Parser String
        nonempty s =
            if String.isEmpty s then
                problem "Name cannot be empty"

            else
                succeed s
    in
    chompWhile (\c -> Char.isAlphaNum c || (c == '_'))
        |> getChompedString
        |> andThen nonempty


{-| Parser for the embedded "range" notation.

The special notation has an embedded "range" notation. Ranges are
delimited by parentheses. Valid values in a range are integers,
",", and "-".

See: <https://falcon-core.readthedocs.io/en/latest/manual/graphs.html#data-stream-connections-between-processors>

-}
parseRangeNotation : String -> Parser (List (Maybe String))
parseRangeNotation name =
    oneOf
        [ succeed (List.map (\n -> Just (name ++ String.fromInt n)))
            |. spaces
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
