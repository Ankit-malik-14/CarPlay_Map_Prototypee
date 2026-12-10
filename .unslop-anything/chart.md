# Chart

- Product: personal maps app prototype with a soft, feminine identity. Mapbox draws the map (themes, emoji place pins); Apple MapKit provides search, directions, Look Around and place details.
- Platform: iOS 27, SwiftUI, iPhone first (iPad target enabled, not reviewed).
- Top tasks: find a place; get directions and navigate.
- Brand: chosen by the user. Soft claymorphism that follows the map theme: each theme gives the interface one palette (`MapTheme.clay`: pastel accent, deep accent, wash, theme-tinted text); everything else is white. Button fills are only surface / accent / destructive; sizes come from `ClaySize` (48 pt round buttons and pills, 64 pt tiles, 16/20/24 pt icons). SF Rounded, Phosphor duotone icons for interface, emoji for places, playful emoji in copy. Tokens live in `Views/Clay.swift`.

## Accepted

- Emoji in copy and headings, and clay depth on cards and buttons: the user's chosen visual identity. (The multi-pastel palette was retired by the user on 2026-12-09 in favor of the theme-following palette.) A quieter one-accent treatment was tried on 2026-12-09 and the user reverted it (see visits/2026-12-09-1716-clay-ui.md). Do not re-flag these as generated tells.
- Emoji place pins on the map: the user's explicit choice.
