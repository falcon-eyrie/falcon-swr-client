module ProcessorNameParser exposing (..)

import FalconProcessor exposing (FalconConnector, FalconProcessor)
import List.Extra as ListE
import Parser
    exposing
        ( (|.)
        , (|=)
        , Parser
        , Step(..)
        , andThen
        , chompWhile
        , getChompedString
        , int
        , loop
        , map
        , oneOf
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


range2 : String -> Parser (List (Maybe String))
range2 name =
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


connectorParser : Parser (List FalconConnector)
connectorParser =
    let
        makeConnector : String -> ( Maybe String, Maybe String ) -> FalconConnector
        makeConnector proc ( prt, slt ) =
            case prt of
                Nothing ->
                    FalconConnector proc Nothing

                Just name ->
                    FalconConnector proc (Just { name = name, slot = slt })
    in
    succeed (\proc -> List.map (makeConnector proc))
        |= parsePart
        |= oneOf
            [ succeed (ListE.lift2 Tuple.pair)
                |. symbol "."
                |= (parsePart |> andThen range2)
                |= oneOf
                    [ succeed identity
                        |. symbol "."
                        |= (parsePart |> andThen range2)
                    , succeed [ Nothing ]
                    ]
            , succeed [ ( Nothing, Nothing ) ]
            ]


parsePart : Parser String
parsePart =
    getChompedString <|
        chompWhile Char.isAlphaNum


saveConnector : FalconConnector -> String
saveConnector ctor =
    case ctor.prt of
        Nothing ->
            "f:" ++ ctor.processor

        Just prt ->
            case prt.slot of
                Nothing ->
                    String.join "." [ "p:" ++ prt.name, "f:" ++ ctor.processor ]

                Just slotName ->
                    String.join "." [ "s:" ++ slotName, "p:" ++ prt.name, "f:" ++ ctor.processor ]
