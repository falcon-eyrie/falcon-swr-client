module Main exposing (main)

import Browser
import File exposing (File)
import File.Select as Select
import Task
import Element exposing (..)
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Element.Input exposing (button, multiline, labelAbove)
import LineChart

type alias RippleEvent =
    { time: Float
    , volts: Float
    }

type alias Model =
    { menu : Bool
    , events : List RippleEvent
    , yaml : Maybe String
    }

init : () -> ( Model, Cmd Msg )
init flags =
    ( { menu = False
      , events = [ RippleEvent 0.0 0.1
                 , RippleEvent 0.1 0.15
                 , RippleEvent 0.15 0.09
                 , RippleEvent 0.25 0.05
                 ]
      , yaml = Nothing
      }
    , Cmd.none
    )

type Msg
    = MainMenu
    | YamlRequested
    | YamlSelected File
    | YamlLoaded String
    | Noop

update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        MainMenu ->
            ( { model | menu = not model.menu }
            , Cmd.none
            )

        YamlRequested ->
            ( model
            , Select.file [".yml", ".yaml"] YamlSelected
            )

        YamlSelected file ->
            ( model
            , Task.perform YamlLoaded (File.toString file)
            )

        YamlLoaded content ->
            ( { model | yaml = Just content, menu = False }
            , Cmd.none
            )

        Noop -> ( model, Cmd.none )

view : Model -> Browser.Document Msg
view model =
    { title = "Falcon Client"
    , body =
        [ Element.layout []
              (column [ width fill ]
                   [ topBar model.menu
                   , mainApp model
                   ]
              )
        ]
    }

topBar : Bool -> Element Msg
topBar show_menu_icon =
    row [ width fill
        , alignTop
        , Background.color (rgb255 55 55 55)
        , padding 30
        , spacing 30
        ]
        [ button
          [ Font.color (rgb255 255 255 255) ]
          { onPress = Just MainMenu
          , label = text (if show_menu_icon then "X" else "☰")
          }
        , el [ alignLeft
             , Font.color (rgb255 255 255 255)
             ]
              (text "Falcon: Ripple Detection")
        ]

mainApp : Model -> Element Msg
mainApp model =
    row [ width fill
        , alignTop
        , Background.color (rgb255 200 200 200)
        ]
        <| List.append
            (if model.menu then
                 [ mainMenu ]
             else
                 [])
            [ mainPlot model.events
            , displayYAML model.yaml
            ]

mainMenu : Element Msg
mainMenu =
    column [ width <| maximum 200 fill
           , height fill
           , Background.color (rgb255 255 0 0)
           , padding 10
           , spacing 10
           , explain Debug.todo
           ]
    [ text "Main Menu"
    , fileSelect
    ]

fileSelect : Element Msg
fileSelect =
    button
        []
        { onPress = Just YamlRequested
        , label = text "Load YAML"
        }


mainPlot : List RippleEvent -> Element Msg
mainPlot events =
    el [ width <| fillPortion 3
       , Background.color (rgb255 195 195 190)
       ]
    <| html
        <| LineChart.view1 .time .volts events

displayYAML : Maybe String -> Element Msg
displayYAML yaml =
    multiline
        [ width <| fillPortion 1
        , height <| maximum 800 fill
        ]
        { onChange = \_ -> Noop
        , text = Maybe.withDefault "No YAML loaded" yaml
        , placeholder = Nothing
        , label = labelAbove [] (text "YAML")
        , spellcheck = False
        }

main : Program () Model Msg
main =
    Browser.document
        { init = init
        , view = view
        , update = update
        , subscriptions = always Sub.none
        }
