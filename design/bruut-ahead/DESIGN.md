# Bruut AHEAD style: design spec

Open `mockup.html` in a browser to see every screen in a phone frame. This file lists the values to build it in SwiftUI. Points below are for a 340 x 736 pt mockup screen; scale to the device.

## Look
- Background: flat black `#070708`. No glows.
- Training days: red wash from the top, about 580 pt tall, fading smoothly to black (eased gradient, no hard line). Top `#FF2A14`, through `#D61B0C`, `#920D08`, `#400707`, to transparent.
- Rest days: same wash in violet, top `#4A33FF`.
- Cards/tiles: `#151517`, corner radius 26, 1 pt inner stroke white at 6%.
- Primary button (only one per screen): lilac `#ECE6F7`, text `#121014`, height 56, fully rounded.
- Done sets: lime `#D4F542`. Water: blue `#4AA3FF` on `#1D2733`.
- Grey text: `#B9B9BF` labels, `#8D8D94` captions.

## Type
- Titles and big numbers: Unbounded Bold, tracking about -3.5%.
- Everything else: Inter.
- Wordmark: "BRUUT" in the app's display font (SF Pro condensed, black weight, italic). On Home it is black `#0A0A0B` on the red, 32 pt, top left.

## Push day Home (top to bottom, all left-aligned, 22 pt side inset)
1. BRUUT wordmark top left, avatar "S" 36 pt circle top right.
2. One line: "Fri, Dec 4 · Good evening, Sam", Inter Medium 14, white 86%.
3. "Push Day", Unbounded Bold 54.
4. Stats in one row: "52 min · 6 exercises · 3 muscles". Numbers Unbounded Bold 20, words Inter Medium 13 grey, 22 pt between items.
5. Halftone dot body, upper half only, trained muscles (chest, shoulders, triceps) bright white, the rest dim. Tap opens the full body.
6. Two equal tiles side by side (16 pt from edges, 8 pt gap, 132 tall):
   - Steps: "7,412", "of 10,000 · 74%", "↑ 12%" chip top right, 20 segment bar.
   - Water: "58 oz", "of 100 oz · 58%", "+8 oz" button top right, blue 20 segment bar. Always ounces.
   - Tapping a tile opens its full screen (hourly detail).
7. "Start push day" lilac button, full width minus 16 pt each side.
8. Bottom nav (below).
Nothing scrolls below; the Home fits one screen. No calories or protein anywhere.

## Bottom nav: expanding tab
- Floating frosted pill, centred, 20 pt above the bottom, 58 tall, fully rounded. Fill dark grey at 82% with blur, 1 pt white 9% stroke.
- Tabs: Home, Train, Progress, You.
- The current tab is a white pill (44 tall) with a black icon and its name, Inter Bold 14. The others are grey `#7D7D84` icons only, 50 x 44.
- Same nav on every main screen.

## Other screens in the mockup
Steps (tapped in), Water (tapped in), rest day Home (violet), workout preview, logging a set. Each uses the same one-line date header style, e.g. "Fri, Dec 4 · Steps".
