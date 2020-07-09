module Main exposing (main)

import Browser
import Element exposing (Element, el, text, row, column, fill, width, height, rgb255, spacing, alignTop, centerX, alignLeft, padding, fillPortion, html, maximum)
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Element.Input exposing (button)
import LineChart

type alias RippleEvent =
    { time: Float
    , volts: Float
    }

type alias Model =
    { count: Int
    , menu : Bool
    , events : List RippleEvent
    }

init : () -> ( Model, Cmd Msg )
init flags =
    ( { count = 0
      , menu = False
      , events = [ RippleEvent 0.0 0.1
                 , RippleEvent 0.1 0.15
                 , RippleEvent 0.15 0.09
                 , RippleEvent 0.25 0.05
                 ]
      }
    , Cmd.none
    )

type Msg
    = Increment
    | Decrement
    | MainMenu

update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Increment ->
            ( { model | count = model.count + 1 }
            , Cmd.none
            )
        Decrement ->
            ( { model | count = model.count - 1 }
            , Cmd.none
            )
        MainMenu -> ( { model | menu = not model.menu }, Cmd.none )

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
            [ mainPlot model.events ]

mainMenu : Element Msg
mainMenu =
    column [ width <| maximum 200 fill
           , height fill
           , Background.color (rgb255 255 0 0)
           ]
    [ text "Menu" ]

mainPlot : List RippleEvent -> Element Msg
mainPlot events =
    el [ width fill
       , Background.color (rgb255 195 195 190)
       ]
    <| html
        <| LineChart.view1 .time .volts events

main : Program () Model Msg
main =
    Browser.document
        { init = init
        , view = view
        , update = update
        , subscriptions = always Sub.none
        }
