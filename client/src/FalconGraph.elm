module FalconGraph exposing
    ( FalconGraph
    , GraphMsg
    , GraphStatus(..)
    , drawGraph
    , loadGraph
    , reset
    , resize
    , saveGraph
    , status
    , update
    )

{-| This module deals with building, displaying, and modifying a Falcon graph from its YAML definition and back.
-}

import Basics.Extra exposing (uncurry)
import Color
import Dict
import FalconControl as FC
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
        , saveState
        , updateState
        )
import Force
import Graph exposing (Edge, Graph, Node, NodeContext)
import Html exposing (Html, input)
import Html.Attributes
import Html.Events exposing (on, onCheck)
import Html.Events.Extra.Mouse as Mouse
import Html.Events.Extra.Wheel as Wheel
import Json.Decode as Json
import List.Extra as ListE
import Math.Vector2 as Crd exposing (Vec2, vec2)
import Monocle.Lens as Lens exposing (Lens)
import Path.LowLevel as SvgPath
import TypedSvg
    exposing
        ( defs
        , g
        , line
        , marker
        , path
        , pattern
        , rect
        , svg
        , text_
        , title
        )
import TypedSvg.Attributes
    exposing
        ( class
        , d
        , fontSize
        , id
        , markerEnd
        , orient
        , refX
        , refY
        , stroke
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
        , CoordinateSystem(..)
        , FontWeight(..)
        , Length(..)
        , MarkerCoordinateSystem(..)
        , Paint(..)
        , Transform(..)
        )
import Yaml.Decode as Yaml exposing (Error(..))
import Yaml.Encode as Encode


{-| Used by the graph library to represent a node in the graph
-}
type alias Entity =
    Force.Entity
        Int
        { value :
            { processor : FalconProcessor
            , width : Float
            , height : Float
            }
        }


{-| The graph type provided by the library with concrete type parameters for nodes (`Entity`)
and edges, pair of `FalconConnector`.
-}
type alias GraphImpl =
    Graph Entity ( FalconConnector, FalconConnector )


{-| What a mouse cursor could be touching: either a node or the canvas.
-}
type ViewElement
    = ViewNode Int Vec2
    | Canvas Vec2


{-| The public graph type exposed by this module.
-}
type alias FalconGraph =
    { graph : GraphImpl -- The graph itself
    , selected : Maybe ViewElement -- Which (if any) node is currently selected
    , viewPort : Vec2 -- The size of the viewport to display the graph in
    , viewPortOffset : Vec2 -- x and y panning of the view on the graph
    , scale : Float -- graph view zoom level
    }


{-| Simulated link between nodes in the graph
-}
type alias Link =
    { source : Int
    , target : Int
    , distance : Float
    , strength : Maybe Float
    }


{-| TEA messages within this view
-}
type GraphMsg
    = DragStart ViewElement
    | DragAt Vec2
    | DragEnd Vec2
    | ZoomIn
    | ZoomOut
    | StateChange Int String State


{-| Graph status values defined by Falcon
-}
type GraphStatus
    = NOGRAPH
    | CONSTRUCTING
    | PREPARING
    | READY
    | STARTING
    | PROCESSING
    | STOPPING


{-| Global top-level key/value mappings provided by Falcon
-}
type alias FalconInfo =
    { version : String
    , environment : String
    , resources : String
    , status : GraphStatus
    , test : Bool
    }


{-| Default display width for a node
-}
nodeWidth : Float
nodeWidth =
    120


{-| Default display height for a node
-}
nodeHeight : Float
nodeHeight =
    40


{-| Parse a YAML graph definition into a `FalconGraph` structure
-}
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
        |> Result.map
            (\graph ->
                FalconGraph graph Nothing (vec2 608 801) (vec2 0 0) 1.0
            )


{-| Encode a `FalconGraph` structure into valid YAML text that can be parsed by Falcon
-}
saveGraph : FalconGraph -> String
saveGraph graph =
    Encode.toString 4 (encodeFalconGraph graph)


{-| Convert a `FalconGraph` structure into SVG
-}
drawGraph : Int -> FalconGraph -> Html GraphMsg
drawGraph viewHeight graph =
    let
        selected : Maybe ( Int, Node Entity )
        selected =
            Maybe.andThen
                (\el ->
                    case el of
                        ViewNode id _ ->
                            Graph.get id graph.graph
                                |> Maybe.map (Tuple.pair id << .node)

                        _ ->
                            Nothing
                )
                graph.selected

        -- Draw the "selected" node last (top)
        nodes : List (Node Entity)
        nodes =
            case selected of
                Nothing ->
                    Graph.nodes graph.graph

                Just ( id, node ) ->
                    List.filter (\n -> n.id /= id) (Graph.nodes graph.graph) ++ [ node ]

        arrowHead : List SvgPath.SubPath
        arrowHead =
            [ { moveto = SvgPath.MoveTo SvgPath.Relative ( 0, 0 )
              , drawtos =
                    [ SvgPath.LineTo SvgPath.Relative [ ( 0, 4 ), ( 4, -2 ) ]
                    , SvgPath.ClosePath
                    ]
              }
            ]

        grid : List SvgPath.SubPath
        grid =
            [ { moveto = SvgPath.MoveTo SvgPath.Absolute ( 0, 0 )
              , drawtos =
                    [ SvgPath.LineTo SvgPath.Absolute [ ( 60, 0 ), ( 60, 60 ), ( 0, 60 ) ]
                    , SvgPath.ClosePath
                    ]
              }
            ]

        definitions : Svg msg
        definitions =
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
                , pattern
                    [ id "grid"
                    , TypedSvg.Attributes.InPx.width 60
                    , TypedSvg.Attributes.InPx.height 60
                    , TypedSvg.Attributes.patternUnits CoordinateSystemUserSpaceOnUse
                    ]
                    [ path
                        [ d (SvgPath.toString grid)
                        , TypedSvg.Attributes.stroke <| Paint Color.grey
                        , TypedSvg.Attributes.InPx.strokeWidth 1
                        , TypedSvg.Attributes.fill <| Paint Color.white
                        ]
                        []
                    ]
                ]

        dragStartHandler : Mouse.Event -> GraphMsg
        dragStartHandler evt =
            DragStart (Canvas << uncurry vec2 <| evt.offsetPos)

        dragHandler : Mouse.Event -> GraphMsg
        dragHandler evt =
            DragAt (uncurry vec2 evt.offsetPos)

        dragEndHandler : Mouse.Event -> GraphMsg
        dragEndHandler evt =
            DragEnd (uncurry vec2 evt.offsetPos)

        wheelHandler : Wheel.Event -> GraphMsg
        wheelHandler evt =
            if evt.deltaY < 0 then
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
            (Crd.getX graph.viewPortOffset)
            (Crd.getY graph.viewPortOffset)
            (Crd.getX graph.viewPort * graph.scale)
            ((toFloat viewHeight - 40) * graph.scale)
        ]
        [ definitions

        -- Background
        , rect
            [ TypedSvg.Attributes.InPx.width 20000
            , TypedSvg.Attributes.InPx.height 20000
            , TypedSvg.Attributes.InPx.x -10000
            , TypedSvg.Attributes.InPx.y -10000
            , TypedSvg.Attributes.fill <| Reference "grid"
            , TypedSvg.Attributes.pointerEvents "all"
            , Mouse.onDown dragStartHandler
            , Mouse.onMove dragHandler
            , Mouse.onUp dragEndHandler
            , Wheel.onWheel wheelHandler
            ]
            []

        -- Connections
        , g [ class [ "links" ] ] <|
            List.map (drawLinkElement graph.graph) <|
                Graph.edges graph.graph

        -- Processors
        , g [ class [ "nodes" ] ] <|
            List.map drawNodeElement nodes
        ]


{-| Change the viewport size
-}
resize : Float -> Float -> FalconGraph -> FalconGraph
resize width height graph =
    let
        resized : Vec2
        resized =
            vec2 width height
    in
    { graph | viewPort = resized }


{-| Reset back to origin pan position and no zoom
-}
reset : FalconGraph -> FalconGraph
reset graph =
    { graph | viewPortOffset = vec2 0 0, scale = 1.0 }


{-| TEA handling of graph messages
-}
update : GraphMsg -> FalconGraph -> ( FalconGraph, Cmd msg )
update msg graph =
    case msg of
        DragStart viewElement ->
            if graph.selected == Nothing then
                ( { graph | selected = Just <| mouseOffset graph viewElement }, Cmd.none )

            else
                ( graph, Cmd.none )

        DragAt position ->
            case graph.selected of
                Just (ViewNode nodeId coord) ->
                    ( { graph
                        | graph =
                            moveNode
                                nodeId
                                (Crd.sub position coord
                                    |> Crd.add
                                        (Crd.scale (1 / graph.scale) graph.viewPortOffset)
                                    |> Crd.scale graph.scale
                                )
                                graph.graph
                      }
                    , Cmd.none
                    )

                Just (Canvas coord) ->
                    ( { graph
                        | viewPortOffset = coordinateMove graph.scale graph.viewPortOffset coord position
                        , selected = Just (Canvas position)
                      }
                    , Cmd.none
                    )

                _ ->
                    ( graph, Cmd.none )

        DragEnd position ->
            case graph.selected of
                Just (ViewNode nodeId coord) ->
                    ( { graph
                        | graph =
                            moveNode
                                nodeId
                                (Crd.sub position coord
                                    |> Crd.add (Crd.scale (1 / graph.scale) graph.viewPortOffset)
                                    |> Crd.scale graph.scale
                                )
                                graph.graph
                        , selected = Nothing
                      }
                    , Cmd.none
                    )

                Just (Canvas coord) ->
                    ( { graph
                        | viewPortOffset = coordinateMove graph.scale graph.viewPortOffset coord position
                        , selected = Nothing
                      }
                    , Cmd.none
                    )

                _ ->
                    ( graph, Cmd.none )

        ZoomIn ->
            ( { graph | scale = graph.scale + 0.1 }, Cmd.none )

        ZoomOut ->
            ( { graph | scale = max 0.1 (graph.scale - 0.1) }, Cmd.none )

        StateChange nodeId stateName state ->
            let
                updatedGraph =
                    changeState nodeId stateName state graph.graph
            in
            ( { graph | graph = updatedGraph }
            , cmdUpdateState updatedGraph nodeId stateName
            )


{-| Parse a string into a `GraphStatus`
-}
status : String -> Result String FalconInfo
status info =
    let
        showYamlError : Yaml.Error -> String
        showYamlError err =
            case err of
                Parsing description ->
                    description

                Decoding description ->
                    description
    in
    Yaml.fromString decodeInfo info
        |> Result.mapError showYamlError



-- HELPERS


cmdUpdateState : GraphImpl -> Int -> String -> Cmd msg
cmdUpdateState graph nodeId stateName =
    case Graph.get nodeId graph of
        Just ctx ->
            saveState ctx.node.label.value.processor stateName
                |> FC.update

        _ ->
            Cmd.none


nodeLens : Lens (NodeContext Entity ( FalconConnector, FalconConnector )) (Node Entity)
nodeLens =
    let
        get a =
            a.node

        set n a =
            { a | node = n }
    in
    Lens get set


labelLens : Lens (Node Entity) Entity
labelLens =
    let
        get a =
            a.label

        set l a =
            { a | label = l }
    in
    Lens get set


processorLens : Lens Entity FalconProcessor
processorLens =
    let
        get a =
            a.value.processor

        set n a =
            let
                val =
                    a.value

                newVal =
                    { val | processor = n }
            in
            { a | value = newVal }
    in
    Lens get set


moveNode : Int -> Vec2 -> GraphImpl -> GraphImpl
moveNode nodeId position graph =
    let
        mover :
            NodeContext Entity ( FalconConnector, FalconConnector )
            -> NodeContext Entity ( FalconConnector, FalconConnector )
        mover ctx =
            Lens.modify
                (Lens.compose nodeLens labelLens)
                (\crd -> { crd | x = Crd.getX position, y = Crd.getY position })
                ctx
    in
    Graph.update nodeId (Maybe.map mover) graph


changeState : Int -> String -> State -> GraphImpl -> GraphImpl
changeState nodeId name state graph =
    let
        changer :
            NodeContext Entity ( FalconConnector, FalconConnector )
            -> NodeContext Entity ( FalconConnector, FalconConnector )
        changer ctx =
            Lens.modify
                (Lens.compose nodeLens (Lens.compose labelLens processorLens))
                (updateState name state)
                ctx
    in
    Graph.update nodeId (Maybe.map changer) graph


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

        displayHeight : StateType -> Float
        displayHeight s =
            case s of
                Boolean _ ->
                    17

                Number _ ->
                    28
    in
    Graph.fromNodesAndEdges
        (processors
            |> List.map
                (\processor ->
                    { processor = processor
                    , width = nodeWidth
                    , height =
                        nodeHeight
                            + (List.map
                                (displayHeight << .value)
                                (Dict.values processor.state)
                                |> List.sum
                              )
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
        (Yaml.at [ "falcon", "version" ]
            (Yaml.oneOf
                [ Yaml.string
                , Yaml.int |> Yaml.map String.fromInt
                ]
            )
        )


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
                    [ Yaml.float
                        |> Yaml.map Number
                    , Yaml.bool
                        |> Yaml.map Boolean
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
        coordinate : Entity -> Vec2
        coordinate e =
            vec2 e.x e.y

        source : Vec2
        source =
            Graph.get edge.from graph
                |> Maybe.map (coordinate << .label << .node)
                |> Maybe.withDefault (vec2 0.0 0.0)

        target : Vec2
        target =
            let
                tgtNode : Maybe Entity
                tgtNode =
                    Graph.get edge.to graph
                        |> Maybe.map (.label << .node)

                target_ =
                    Maybe.map coordinate tgtNode
                        |> Maybe.withDefault (vec2 0.0 0.0)

                nodeDimensions : ( Float, Float )
                nodeDimensions =
                    Maybe.map (\node -> ( node.value.height / 2, node.value.width / 2 )) tgtNode
                        |> Maybe.withDefault ( 0, 0 )

                diff : Vec2
                diff =
                    Crd.sub target_ source
            in
            case
                ( abs (Crd.getY diff) < abs (Crd.getX diff)
                , Crd.getY source > Crd.getY target_
                )
            of
                ( False, True ) ->
                    vec2
                        (Crd.getX target_)
                        (Crd.getY target_ + Tuple.first nodeDimensions)

                ( False, False ) ->
                    vec2
                        (Crd.getX target_)
                        (Crd.getY target_ - Tuple.first nodeDimensions)

                ( True, False ) ->
                    vec2
                        (if Crd.getX target_ > Crd.getX source then
                            Crd.getX target_ - Tuple.second nodeDimensions

                         else
                            Crd.getX target_ + Tuple.second nodeDimensions
                        )
                        (Crd.getY target_ - Tuple.first nodeDimensions)

                ( True, True ) ->
                    vec2
                        (if Crd.getX target_ > Crd.getX source then
                            Crd.getX target_ - Tuple.second nodeDimensions

                         else
                            Crd.getX target_ + Tuple.second nodeDimensions
                        )
                        (Crd.getY target_ + Tuple.first nodeDimensions)
    in
    line
        [ strokeWidth 3
        , stroke <| Paint Color.blue
        , x1 <| Crd.getX source
        , y1 <| Crd.getY source
        , x2 <| Crd.getX target
        , y2 <| Crd.getY target
        , markerEnd "url(#arrow)"
        ]
        []


handleInput : Int -> String -> State -> String -> GraphMsg
handleInput nodeId name state input =
    let
        newState : State
        newState =
            case state.value of
                Boolean _ ->
                    state

                Number old ->
                    State
                        (Number
                            (String.toFloat input
                                |> Maybe.withDefault old
                            )
                        )
                        state.permission
    in
    StateChange nodeId name newState


handleChecked : Int -> String -> State -> Bool -> GraphMsg
handleChecked nodeId name state checked =
    let
        newState : State
        newState =
            case state.value of
                Boolean _ ->
                    State (Boolean checked) state.permission

                _ ->
                    state
    in
    StateChange nodeId name newState


handleChange : Int -> String -> State -> Json.Decoder GraphMsg
handleChange nodeId name state =
    let
        toFloat value =
            String.toFloat value
                |> Maybe.withDefault 0
                |> Json.succeed
    in
    Json.map (\val -> StateChange nodeId name (State (Number val) state.permission))
        (Json.at
            [ "target", "value" ]
            Json.string
            |> Json.andThen toFloat
        )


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

        nodeName : String
        nodeName =
            node.label.value.processor.name

        showState : ( String, State ) -> Html GraphMsg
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
                            , Html.Attributes.id (nodeName ++ name)
                            , Html.Attributes.style "height" "8px"
                            , Html.Attributes.disabled (state.permission /= Write)
                            , onCheck (handleChecked node.id name state)
                            ]
                            []
                        , Html.label
                            [ Html.Attributes.for (nodeName ++ name)
                            , Html.Attributes.style "font-size" "10px"
                            ]
                            [ Html.text name ]
                        ]

                Number n ->
                    Html.div
                        [ Html.Attributes.style "width"
                            (String.fromFloat width ++ "px")
                        ]
                        [ Html.label
                            [ Html.Attributes.for (nodeName ++ name)
                            , Html.Attributes.style "font-size" "10px"
                            , Html.Attributes.style "display" "block"
                            ]
                            [ Html.text name ]
                        , Html.input
                            [ Html.Attributes.type_ "number"
                            , Html.Attributes.id (nodeName ++ name)
                            , Html.Attributes.style "height" "12px"
                            , Html.Attributes.style "width" "90%"
                            , Html.Attributes.style "display" "block"
                            , Html.Attributes.value (String.fromFloat n)
                            , Html.Attributes.disabled (state.permission /= Write)
                            , on "change" (handleChange node.id name state)
                            ]
                            []
                        ]
    in
    g []
        ([ rect
            -- Main node body
            [ TypedSvg.Attributes.InPx.width width
            , TypedSvg.Attributes.InPx.height (node.label.value.height + 5)
            , TypedSvg.Attributes.InPx.rx 3
            , TypedSvg.Attributes.InPx.x left
            , TypedSvg.Attributes.InPx.y top
            , TypedSvg.Attributes.fill <| Paint <| Color.rgb255 100 150 250
            , TypedSvg.Attributes.pointerEvents "none"
            , stroke <| Paint <| Color.black
            , strokeWidth 1
            ]
            [ title [] [ Html.text nodeName ]
            ]
         , rect
            -- Mouse click area
            [ TypedSvg.Attributes.InPx.width (width - 20)
            , TypedSvg.Attributes.InPx.height 10
            , TypedSvg.Attributes.InPx.x (left + 10)
            , TypedSvg.Attributes.InPx.y (top + 0.5)
            , TypedSvg.Attributes.fill <| Paint Color.grey
            , TypedSvg.Attributes.pointerEvents "visible"
            , Mouse.onDown
                (\evt ->
                    DragStart
                        (ViewNode node.id <|
                            uncurry vec2 evt.offsetPos
                        )
                )
            , Mouse.onMove (\evt -> DragAt (uncurry vec2 evt.offsetPos))
            , Mouse.onUp (\evt -> DragEnd (uncurry vec2 evt.offsetPos))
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
            , TypedSvg.Attributes.pointerEvents "none"
            ]
            [ TypedSvg.Core.text node.label.value.processor.name ]
         , text_
            [ TypedSvg.Attributes.InPx.x (left + 3)
            , TypedSvg.Attributes.InPx.y (top + 34)
            , fontSize (Px 10)
            , TypedSvg.Attributes.fontWeight FontWeightBold
            , TypedSvg.Attributes.pointerEvents "none"
            ]
            [ TypedSvg.Core.text node.label.value.processor.class ]
         ]
            -- Options
            ++ (if Dict.size node.label.value.processor.state > 0 then
                    [ foreignObject
                        [ TypedSvg.Attributes.InPx.width (width - 4)
                        , TypedSvg.Attributes.InPx.height (node.label.value.height - 36)
                        , TypedSvg.Attributes.InPx.x (left + 2)
                        , TypedSvg.Attributes.InPx.y (top + 36)
                        , Html.Attributes.style "display" "flex"
                        , Html.Attributes.style "flex-direction" "column"
                        , Html.Attributes.style "padding-top" "5px"
                        ]
                        (List.map
                            showState
                            (Dict.toList node.label.value.processor.state)
                        )
                    ]

                else
                    []
               )
        )


coordinateMove : Float -> Vec2 -> Vec2 -> Vec2 -> Vec2
coordinateMove scale toMove start end =
    Crd.sub start end
        |> Crd.scale scale
        |> Crd.add toMove


mouseToCanvas : Float -> Vec2 -> Vec2 -> Vec2
mouseToCanvas scale offset mouse =
    Crd.add mouse offset
        |> Crd.scale scale


mouseOffset : FalconGraph -> ViewElement -> ViewElement
mouseOffset graph ve =
    let
        offsetNode : Vec2 -> NodeContext Entity ( FalconConnector, FalconConnector ) -> Vec2
        offsetNode mouse ctx =
            Crd.sub
                (mouseToCanvas
                    graph.scale
                    (Crd.scale (1 / graph.scale) graph.viewPortOffset)
                    mouse
                )
                (vec2 ctx.node.label.x ctx.node.label.y)
                |> Crd.scale (1 / graph.scale)
    in
    case ve of
        Canvas c ->
            Canvas c

        ViewNode id mouse ->
            let
                offset =
                    Maybe.map (offsetNode mouse) (Graph.get id graph.graph)
                        |> Maybe.withDefault (vec2 0.0 0.0)
            in
            ViewNode id offset


decodeInfo : Yaml.Decoder FalconInfo
decodeInfo =
    let
        decodeGraphState : String -> Yaml.Decoder GraphStatus
        decodeGraphState state =
            case state of
                "NOGRAPH" ->
                    Yaml.succeed NOGRAPH

                "CONSTRUCTING" ->
                    Yaml.succeed CONSTRUCTING

                "PREPARING" ->
                    Yaml.succeed PREPARING

                "READY" ->
                    Yaml.succeed READY

                "STARTING" ->
                    Yaml.succeed STARTING

                "PROCESSING" ->
                    Yaml.succeed PROCESSING

                "STOPPING" ->
                    Yaml.succeed STOPPING

                _ ->
                    Yaml.fail ("Unknown graph state: " ++ state)
    in
    Yaml.map5 FalconInfo
        (Yaml.field "Falcon version" Yaml.string)
        (Yaml.field "run_environment_root" Yaml.string)
        (Yaml.field "resource_root" Yaml.string)
        (Yaml.field "graph_state" Yaml.string |> Yaml.andThen decodeGraphState)
        (Yaml.field "default_test_flag" Yaml.bool)
