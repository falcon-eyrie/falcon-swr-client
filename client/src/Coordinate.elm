module Coordinate exposing (Coordinate, add, diff, scale)

{-| Represent 2D cartesian coordinates and operations
on those coordinates.,

@docs Coordinate, add, diff, scale

-}


{-| A 2 dimensional cartensian coordinate
-}
type alias Coordinate =
    { x : Float
    , y : Float
    }


{-| Add 2 coordinates together
-}
add : Coordinate -> Coordinate -> Coordinate
add a b =
    Coordinate (a.x + b.x) (a.y + b.y)


{-| Subtract a coordinate from another coordinate
-}
diff : Coordinate -> Coordinate -> Coordinate
diff a b =
    Coordinate (a.x - b.x) (a.y - b.y)


{-| Scale a coordinate according to a factor
-}
scale : Float -> Coordinate -> Coordinate
scale factor a =
    Coordinate (factor * a.x) (factor * a.y)
