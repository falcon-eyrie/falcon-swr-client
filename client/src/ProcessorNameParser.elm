module ProcessorNameParser exposing (extractNames)

import Parser
    exposing
        ( (|.)
        , (|=)
        , Parser
        , andThen
        , chompUntilEndOr
        , end
        , getChompedString
        , int
        , oneOf
        , run
        , succeed
        , token
        )


extractNames : String -> List String
extractNames name =
    case run nameParser name of
        Ok names ->
            names

        Err _ ->
            []


range : String -> Parser (List String)
range name =
    oneOf
        [ succeed
            (\start end ->
                List.range start end
                    |> List.map (String.fromInt >> String.append (String.trim name))
            )
            |. token "("
            |= int
            |. token "-"
            |= int
            |. token ")"
            |. end
        , succeed [ String.trim name ]
            |. end
        ]


nameParser : Parser (List String)
nameParser =
    succeed ()
        |. chompUntilEndOr "("
        |> getChompedString
        |> andThen range
