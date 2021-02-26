module FalconGraph exposing
    ( FalconGraph
    , GraphMsg
    , drawGraph
    , loadGraph
    , resize
    , saveGraph
    , update
    )

import Basics.Extra exposing (uncurry)
import Color
import Coordinate as Crd exposing (Coordinate)
import Dict
import FalconProcessor
    exposing
        ( FalconConnector
        , FalconProcessor
        , State
        , StatePermission(..)
        , StateType(..)
        , parseConnector
        , parseProcessor
        , saveConnector
        )
import Force
import Graph exposing (Edge, Graph, Node, NodeContext)
import Html exposing (Html)
import Html.Attributes
import Html.Events.Extra.Mouse as Mouse
import Html.Events.Extra.Wheel as Wheel
import List.Extra as ListE
import Monocle.Lens as Lens exposing (Lens)
import Path.LowLevel as SvgPath
import TypedSvg
    exposing
        ( defs
        , g
        , line
        , marker
        , path
        , rect
        , svg
        , text_
        , title
        )
import TypedSvg.Attributes
    exposing
        ( class
        , d
        , dy
        , fontSize
        , id
        , markerEnd
        , markerUnits
        , orient
        , refX
        , refY
        , stroke
        , textAnchor
        , transform
        )
import TypedSvg.Attributes.InPx
    exposing
        ( markerHeight
        , markerWidth
        , strokeWidth
        , x1
        , x2
        , y1
        , y2
        )
import TypedSvg.Core exposing (Svg, foreignObject)
import TypedSvg.Types
    exposing
        ( AnchorAlignment(..)
        , FontWeight(..)
        , Length(..)
        , MarkerCoordinateSystem(..)
        , Paint(..)
        , Transform(..)
        , em
        )
import Yaml.Decode as Yaml
import Yaml.Encode as Encode


type alias Entity =
    Force.Entity
        Int
        { value :
            { processor : FalconProcessor
            , width : Float
            , height : Float
            }
        }


type alias GraphImpl =
    Graph Entity ( FalconConnector, FalconConnector )


type ViewElement
    = ViewNode Int Coordinate
    | Canvas Coordinate


type alias FalconGraph =
    { graph : GraphImpl
    , selected : Maybe ViewElement
    , viewPort : Coordinate
    , viewPortOffset : Coordinate
    , scale : Float
    }


type alias Link =
    { source : Int
    , target : Int
    , distance : Float
    , strength : Maybe Float
    }


type GraphMsg
    = DragStart ViewElement
    | DragAt Coordinate
    | DragEnd Coordinate
    | ZoomIn
    | ZoomOut


nodeWidth : Float
nodeWidth =
    120


nodeHeight : Float
nodeHeight =
    40


loadGraph : String -> Result String FalconGraph
loadGraph yaml =
    let
        errorMessage : Yaml.Error -> String
        errorMessage err =
            case err of
                Yaml.Parsing msg ->
                    "Parsing graph: " ++ msg

                Yaml.Decoding msg ->
                    "Decoding graph: " ++ msg
    in
    Yaml.fromString decodeFalconGraph yaml
        |> Result.mapError errorMessage
        |> Result.map (\graph -> FalconGraph graph Nothing (Coordinate 608 801) (Coordinate 0 0) 1.0)


saveGraph : FalconGraph -> String
saveGraph graph =
    Encode.toString 4 (encodeFalconGraph graph)


drawGraph : Int -> FalconGraph -> Html GraphMsg
drawGraph viewHeight graph =
    let
        nodes : List (Node Entity)
        nodes =
            Graph.nodes graph.graph

        arrowHead : List SvgPath.SubPath
        arrowHead =
            [ { moveto = SvgPath.MoveTo SvgPath.Relative ( 0, 0 )
              , drawtos =
                    [ SvgPath.LineTo SvgPath.Relative [ ( 0, 4 ), ( 4, -2 ) ]
                    , SvgPath.ClosePath
                    ]
              }
            ]

        defineArrow : Svg msg
        defineArrow =
            defs []
                [ marker
                    [ id "arrow"
                    , markerWidth 10
                    , markerHeight 10
                    , refX "3"
                    , refY "2"
                    , orient "auto"
                    ]
                    [ path
                        [ d (SvgPath.toString arrowHead)
                        , TypedSvg.Attributes.fill <| Paint Color.blue
                        ]
                        []
                    ]
                ]

        dragStartHandler : Mouse.Event -> GraphMsg
        dragStartHandler evt =
            DragStart (Canvas << uncurry Coordinate <| evt.offsetPos)

        dragHandler : Mouse.Event -> GraphMsg
        dragHandler evt =
            DragAt (uncurry Coordinate <| evt.offsetPos)

        dragEndHandler : Mouse.Event -> GraphMsg
        dragEndHandler evt =
            DragEnd (uncurry Coordinate <| evt.offsetPos)

        wheelHandler : Wheel.Event -> GraphMsg
        wheelHandler evt =
            if evt.deltaY > 0 then
                ZoomOut

            else
                ZoomIn
    in
    svg
        [ Html.Attributes.style "display" "block"
        , Html.Attributes.style "height" "100%"
        , Html.Attributes.style "width" "100%"
        , Html.Attributes.id "graph-view"
        , TypedSvg.Attributes.viewBox
            graph.viewPortOffset.x
            graph.viewPortOffset.y
            (graph.viewPort.x * graph.scale)
            ((toFloat viewHeight - 40) * graph.scale)
        , Mouse.onDown dragStartHandler
        , Mouse.onMove dragHandler
        , Mouse.onUp dragEndHandler
        , Wheel.onWheel wheelHandler
        ]
        [ defineArrow
        , g [ class [ "links" ] ] <|
            List.map (drawLinkElement graph.graph) <|
                Graph.edges graph.graph
        , g [ class [ "nodes" ] ] <|
            List.map drawNodeElement nodes
        ]


resize : Float -> Float -> FalconGraph -> FalconGraph
resize width height graph =
    let
        resized : Coordinate
        resized =
            Coordinate width graph.viewPort.y
    in
    { graph | viewPort = resized }


update : GraphMsg -> FalconGraph -> FalconGraph
update msg graph =
    case msg of
        DragStart viewElement ->
            if graph.selected == Nothing then
                { graph | selected = Just <| mouseOffset graph viewElement }

            else
                graph

        DragAt position ->
            case graph.selected of
                Just (ViewNode nodeId coord) ->
                    { graph
                        | graph =
                            moveNode
                                nodeId
                                (Crd.diff position coord
                                    |> Crd.add
                                        (Crd.scale (1 / graph.scale) graph.viewPortOffset)
                                    |> Crd.scale graph.scale
                                )
                                graph.graph
                    }

                Just (Canvas coord) ->
                    { graph
                        | viewPortOffset = coordinateMove graph.scale graph.viewPortOffset coord position
                        , selected = Just (Canvas position)
                    }

                _ ->
                    graph

        DragEnd position ->
            case graph.selected of
                Just (ViewNode nodeId coord) ->
                    { graph
                        | graph =
                            moveNode
                                nodeId
                                (Crd.diff position coord
                                    |> Crd.add (Crd.scale (1 / graph.scale) graph.viewPortOffset)
                                    |> Crd.scale graph.scale
                                )
                                graph.graph
                        , selected = Nothing
                    }

                Just (Canvas coord) ->
                    { graph
                        | viewPortOffset = coordinateMove graph.scale graph.viewPortOffset coord position
                        , selected = Nothing
                    }

                _ ->
                    graph

        ZoomIn ->
            { graph | scale = graph.scale + 0.1 }

        ZoomOut ->
            { graph | scale = graph.scale - 0.1 }



-- HELPERS


moveNode : Int -> Coordinate -> GraphImpl -> GraphImpl
moveNode nodeId position graph =
    let
        node : Lens (NodeContext Entity ( FalconConnector, FalconConnector )) (Node Entity)
        node =
            let
                get a =
                    a.node

                set n a =
                    { a | node = n }
            in
            Lens get set

        label : Lens (Node Entity) Entity
        label =
            let
                get a =
                    a.label

                set l a =
                    { a | label = l }
            in
            Lens get set

        mover :
            NodeContext Entity ( FalconConnector, FalconConnector )
            -> NodeContext Entity ( FalconConnector, FalconConnector )
        mover ctx =
            Lens.modify
                (Lens.compose node label)
                (\crd -> { crd | x = position.x, y = position.y })
                ctx
    in
    Graph.update nodeId (Maybe.map mover) graph


makeGraph : List FalconProcessor -> List ( FalconConnector, FalconConnector ) -> GraphImpl
makeGraph processors connectors =
    let
        checkConnected : ( FalconProcessor, FalconProcessor, ( FalconConnector, FalconConnector ) ) -> Bool
        checkConnected ( p1, p2, ( c1, c2 ) ) =
            p1.name == c1.processor && p2.name == c2.processor

        whereIs : FalconProcessor -> List FalconProcessor -> Maybe Int
        whereIs p ps =
            List.indexedMap Tuple.pair ps
                |> ListE.find (\( _, proc ) -> proc.name == p.name)
                |> Maybe.map Tuple.first

        edges : List (Edge ( FalconConnector, FalconConnector ))
        edges =
            ListE.lift3 (\p1 p2 conn -> ( p1, p2, conn ))
                processors
                processors
                connectors
                |> List.filter checkConnected
                |> List.map (\( p1, p2, cs ) -> ( whereIs p1 processors, whereIs p2 processors, cs ))
                |> List.filterMap
                    (\ps ->
                        case ps of
                            ( Just a, Just b, cs ) ->
                                Just ( a, b, cs )

                            _ ->
                                Nothing
                    )
                |> List.map (\( p1, p2, cs ) -> Edge p1 p2 cs)

        links : List Link
        links =
            List.map (\edge -> Link edge.from edge.to 200 (Just 2)) edges

        forces : List (Force.Force Int)
        forces =
            [ Force.customLinks 1 links
            , Force.manyBodyStrength -240 <| List.range 0 (List.length processors)
            , Force.center 250 400 -- TODO: These should be dynamic on the window size
            ]
    in
    Graph.fromNodesAndEdges
        (processors
            |> List.map
                (\processor ->
                    { processor = processor
                    , width = nodeWidth
                    , height = nodeHeight + (toFloat (Dict.size processor.state) * 10)
                    }
                )
            |> List.indexedMap Force.entity
            |> Force.computeSimulation (Force.simulation forces)
            |> List.map (\node -> Node node.id node)
        )
        edges


decodeFalconGraph : Yaml.Decoder GraphImpl
decodeFalconGraph =
    Yaml.map4 (\procs conns opts _ -> makeGraph (attachOptions procs opts) conns)
        (Yaml.at [ "graph", "processors" ] decodeProcessors)
        (Yaml.at [ "graph", "connections" ] decodeConnections)
        (Yaml.maybe (Yaml.field "options" decodeOptions)
            |> Yaml.andThen
                (\opt ->
                    Yaml.succeed <| Maybe.withDefault Dict.empty opt
                )
        )
        (Yaml.at [ "falcon", "version" ] Yaml.float)


decodeConnections : Yaml.Decoder (List ( FalconConnector, FalconConnector ))
decodeConnections =
    let
        listToTuple : List a -> Maybe ( a, a )
        listToTuple xs =
            case xs of
                fst :: snd :: [] ->
                    Just ( fst, snd )

                _ ->
                    Nothing

        endPoints : String -> Maybe (List ( FalconConnector, FalconConnector ))
        endPoints s =
            String.split "=" s
                |> List.map parseConnector
                |> listToTuple
                |> Maybe.map (uncurry ListE.zip)

        parse : String -> Yaml.Decoder (List ( FalconConnector, FalconConnector ))
        parse s =
            case endPoints s of
                Just connectors ->
                    Yaml.succeed connectors

                _ ->
                    Yaml.fail ("Cannot determine connections from '" ++ s ++ "'")

        flatten : List (List a) -> Yaml.Decoder (List a)
        flatten xs =
            ListE.andThen identity xs
                |> Yaml.succeed
    in
    Yaml.list (Yaml.string |> Yaml.andThen parse)
        |> Yaml.andThen flatten


decodeProcessors : Yaml.Decoder (List FalconProcessor)
decodeProcessors =
    let
        createProcessor : ( String, ( String, Maybe (Dict.Dict String Yaml.Value), Maybe (Dict.Dict String State) ) ) -> List FalconProcessor
        createProcessor ( name, ( class, options, state ) ) =
            String.trim name
                |> parseProcessor
                |> List.map
                    (\n ->
                        FalconProcessor n
                            class
                            []
                            (Maybe.withDefault Dict.empty options)
                            (Maybe.withDefault Dict.empty state)
                    )
    in
    Yaml.dict
        (Yaml.map3 (\cls opt state -> ( cls, opt, state ))
            (Yaml.field "class" Yaml.string)
            (Yaml.maybe (Yaml.field "options" (Yaml.dict Yaml.value)))
            (Yaml.maybe (Yaml.field "states" decodeState))
        )
        |> Yaml.andThen
            (Yaml.succeed
                << ListE.andThen identity
                << List.map createProcessor
                << Dict.toList
            )


decodeOptions : Yaml.Decoder (Dict.Dict String (Dict.Dict String Yaml.Value))
decodeOptions =
    Yaml.maybe (Yaml.dict <| Yaml.field "options" (Yaml.dict Yaml.value))
        |> Yaml.andThen (\a -> Yaml.succeed (Maybe.withDefault Dict.empty a))


decodeState : Yaml.Decoder (Dict.Dict String State)
decodeState =
    let
        permission : String -> StatePermission
        permission val =
            case val of
                "W" ->
                    Write

                "R" ->
                    Read

                _ ->
                    None
    in
    Yaml.dict
        (Yaml.map2 State
            (Yaml.field "value" <|
                Yaml.oneOf
                    [ Yaml.int
                        |> Yaml.map (\v -> Boolean <| not (v == 0))
                    , Yaml.float
                        |> Yaml.map (\v -> Number v)
                    ]
            )
            (Yaml.field "permission" Yaml.string |> Yaml.map permission)
        )


attachOptions : List FalconProcessor -> Dict.Dict String (Dict.Dict String Yaml.Value) -> List FalconProcessor
attachOptions procs opts =
    let
        attachOptionsImpl : FalconProcessor -> FalconProcessor
        attachOptionsImpl proc =
            FalconProcessor
                proc.name
                proc.class
                proc.ports
                (Dict.union
                    proc.options
                    (Maybe.withDefault Dict.empty (Dict.get proc.name opts))
                )
                proc.state
    in
    List.map attachOptionsImpl procs


encodeFalconGraph : FalconGraph -> Encode.Encoder
encodeFalconGraph graph =
    Encode.record
        [ ( "falcon", Encode.record [ ( "version", Encode.float 1.0 ) ] )
        , ( "graph"
          , Encode.record
                [ ( "processors"
                  , encodeProcessors <|
                        List.map (.processor << .value << .label) <|
                            Graph.nodes graph.graph
                  )
                , ( "connections"
                  , encodeConnections (List.map .label (Graph.edges graph.graph))
                  )
                ]
          )
        , ( "options"
          , encodeOptions <|
                Dict.fromList <|
                    List.map
                        (\node ->
                            ( node.label.value.processor.name
                            , node.label.value.processor.options
                            )
                        )
                    <|
                        Graph.nodes graph.graph
          )
        ]


encodeProcessors : List FalconProcessor -> Encode.Encoder
encodeProcessors processors =
    let
        encodeProcessor : FalconProcessor -> Encode.Encoder
        encodeProcessor proc =
            Encode.record
                [ ( "class", Encode.string proc.class )
                ]
    in
    List.map (\proc -> ( proc.name, proc )) processors
        |> Dict.fromList
        |> Encode.dict identity encodeProcessor


encodeConnections : List ( FalconConnector, FalconConnector ) -> Encode.Encoder
encodeConnections =
    let
        encodeConnection : ( FalconConnector, FalconConnector ) -> Encode.Encoder
        encodeConnection ( from, to ) =
            Encode.string
                (saveConnector from ++ "=" ++ saveConnector to)
    in
    Encode.list encodeConnection


encodeOptions : Dict.Dict String (Dict.Dict String Yaml.Value) -> Encode.Encoder
encodeOptions opts =
    let
        encodeOptionDict : Dict.Dict String Yaml.Value -> Encode.Encoder
        encodeOptionDict options =
            Encode.record
                [ ( "options", Encode.dict identity Encode.value options )
                ]
    in
    Dict.filter (\_ v -> Dict.size v > 0) opts
        |> Encode.dict identity encodeOptionDict


drawLinkElement : GraphImpl -> Edge ( FalconConnector, FalconConnector ) -> Svg msg
drawLinkElement graph edge =
    let
        coordinate : Entity -> Coordinate
        coordinate e =
            Coordinate e.x e.y

        source : Coordinate
        source =
            Graph.get edge.from graph
                |> Maybe.map (coordinate << .label << .node)
                |> Maybe.withDefault (Coordinate 0.0 0.0)

        target : Coordinate
        target =
            let
                tgtNode : Maybe Entity
                tgtNode =
                    Graph.get edge.to graph
                        |> Maybe.map (.label << .node)

                target_ =
                    Maybe.map coordinate tgtNode
                        |> Maybe.withDefault (Coordinate 0.0 0.0)

                nodeDimensions : ( Float, Float )
                nodeDimensions =
                    Maybe.map (\node -> ( node.value.height / 2, node.value.width / 2 )) tgtNode
                        |> Maybe.withDefault ( 0, 0 )
            in
            case
                ( abs (target_.y - source.y) < abs (target_.x - source.x)
                , source.y > target_.y
                )
            of
                ( False, True ) ->
                    Coordinate
                        target_.x
                        (target_.y + Tuple.first nodeDimensions)

                ( False, False ) ->
                    Coordinate
                        target_.x
                        (target_.y - Tuple.first nodeDimensions)

                ( True, False ) ->
                    Coordinate
                        (if target_.x > source.x then
                            target_.x - Tuple.second nodeDimensions

                         else
                            target_.x + Tuple.second nodeDimensions
                        )
                        (target_.y - Tuple.first nodeDimensions)

                ( True, True ) ->
                    Coordinate
                        (if target_.x > source.x then
                            target_.x - Tuple.second nodeDimensions

                         else
                            target_.x + Tuple.second nodeDimensions
                        )
                        (target_.y + Tuple.first nodeDimensions)
    in
    line
        [ strokeWidth 3
        , stroke <| Paint Color.blue
        , x1 source.x
        , y1 source.y
        , x2 target.x
        , y2 target.y
        , markerEnd "url(#arrow)"
        ]
        []


drawNodeElement : Node Entity -> Svg GraphMsg
drawNodeElement node =
    let
        top : Float
        top =
            node.label.y - (node.label.value.height / 2)

        left : Float
        left =
            node.label.x - (node.label.value.width / 2)

        width : Float
        width =
            node.label.value.width

        showState : ( String, State ) -> Html msg
        showState ( name, state ) =
            case state.value of
                Boolean b ->
                    Html.div
                        [ Html.Attributes.style "margin-top" "-5px"
                        , Html.Attributes.style "width" (String.fromFloat width ++ "px")
                        ]
                        [ Html.input
                            [ Html.Attributes.type_ "checkbox"
                            , Html.Attributes.checked b
                            , Html.Attributes.id name
                            , Html.Attributes.style "height" "8px"
                            ]
                            []
                        , Html.label
                            [ Html.Attributes.for name
                            , Html.Attributes.style "font-size" "10px"
                            ]
                            [ Html.text name ]
                        ]

                Number n ->
                    Html.div
                        [ Html.Attributes.style "margin-top" "-5px"
                        , Html.Attributes.style "width" (String.fromFloat width ++ "px")
                        ]
                        [ Html.label
                            [ Html.Attributes.for name
                            , Html.Attributes.style "font-size" "10px"
                            ]
                            [ Html.text name ]
                        , Html.input
                            [ Html.Attributes.type_ "number"
                            , Html.Attributes.id name
                            , Html.Attributes.style "height" "10px"
                            , Html.Attributes.style "width" "90%"
                            , Html.Attributes.style "margin-top" "-5px"
                            , Html.Attributes.value (String.fromFloat n)
                            ]
                            []
                        ]
    in
    g []
        ([ rect
            -- Main node body
            [ TypedSvg.Attributes.InPx.width width
            , TypedSvg.Attributes.InPx.height node.label.value.height
            , TypedSvg.Attributes.InPx.rx 3
            , TypedSvg.Attributes.InPx.x left
            , TypedSvg.Attributes.InPx.y top
            , TypedSvg.Attributes.fill <| Paint Color.red
            , stroke <| Paint <| Color.black
            , strokeWidth 1
            ]
            [ title [] [ Html.text node.label.value.processor.name ]
            ]
         , rect
            -- Mouse click area
            [ TypedSvg.Attributes.InPx.width (width - 20)
            , TypedSvg.Attributes.InPx.height 10
            , TypedSvg.Attributes.InPx.x (left + 10)
            , TypedSvg.Attributes.InPx.y (top + 0.5)
            , TypedSvg.Attributes.fill <| Paint Color.grey
            , Mouse.onDown (\evt -> DragStart (ViewNode node.id <| uncurry Coordinate evt.offsetPos))
            ]
            []
         , line
            [ x1 left
            , y1 (top + 11)
            , x2 (left + width)
            , y2 (top + 11)
            , stroke <| Paint Color.black
            ]
            []
         , text_
            [ TypedSvg.Attributes.InPx.x (left + 3)
            , TypedSvg.Attributes.InPx.y (top + 22)
            , fontSize (Px 10)
            ]
            [ TypedSvg.Core.text node.label.value.processor.name ]
         , text_
            [ TypedSvg.Attributes.InPx.x (left + 3)
            , TypedSvg.Attributes.InPx.y (top + 34)
            , fontSize (Px 10)
            , TypedSvg.Attributes.fontWeight FontWeightBold
            ]
            [ TypedSvg.Core.text node.label.value.processor.class ]
         ]
            -- Options
            ++ [ foreignObject
                    [ TypedSvg.Attributes.InPx.width (width - 4)
                    , TypedSvg.Attributes.InPx.height (node.label.value.height - 36)
                    , TypedSvg.Attributes.InPx.x (left + 2)
                    , TypedSvg.Attributes.InPx.y (top + 36)
                    , Html.Attributes.style "display" "flex"
                    , Html.Attributes.style "flex-direction" "column"
                    ]
                    (List.map showState (Dict.toList node.label.value.processor.state))
               ]
        )


coordinateMove : Float -> Coordinate -> Coordinate -> Coordinate -> Coordinate
coordinateMove scale toMove start end =
    let
        delta : Coordinate
        delta =
            Crd.diff start end |> Crd.scale scale
    in
    Crd.add toMove delta


coordinateAdd : Float -> Coordinate -> Coordinate -> Coordinate
coordinateAdd scale a b =
    Crd.add a b
        |> Crd.scale scale


coordinateDifference : Float -> Coordinate -> Coordinate -> Coordinate
coordinateDifference scale a b =
    Crd.diff a b
        |> Crd.scale scale


mouseToCanvas : Float -> Coordinate -> Coordinate -> Coordinate
mouseToCanvas scale offset mouse =
    Crd.add mouse offset
        |> Crd.scale scale


mouseOffset : FalconGraph -> ViewElement -> ViewElement
mouseOffset graph ve =
    case ve of
        Canvas c ->
            Canvas c

        ViewNode id mouse ->
            let
                offset =
                    Maybe.map
                        (\ctx ->
                            Crd.diff
                                (mouseToCanvas
                                    graph.scale
                                    (Crd.scale (1 / graph.scale) graph.viewPortOffset)
                                    mouse
                                )
                                (Coordinate ctx.node.label.x ctx.node.label.y)
                                |> Crd.scale (1 / graph.scale)
                        )
                        (Graph.get id graph.graph)
                        |> Maybe.withDefault (Coordinate 0.0 0.0)
            in
            ViewNode id offset
