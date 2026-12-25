# Wyskr design

Wyskr looks native to the Mac and feels calm. It uses Apple's own controls and typeface, with a light brand on top: an app icon, a menu bar icon, one accent colour, and a short guide to how it sounds.

## Colour

The accent colour is teal, from the app icon's background: `#0B7A7C` in light mode and `#138284` in dark, both with white text on them. It stays apart from the green, yellow, and red that show status. macOS uses it when a person's accent colour is set to Multicolour, and their own choice wins otherwise. Everything else is a system colour.

## Typography

The system typeface and Apple's text styles.

## Layout and components

- **Menu bar panel:** for a quick look and for starting or stopping a server. Layout: TBD.
- **Window:** more room for each project's details. Layout: TBD.

## Icons

The brand is a black cat lit from behind, calm and a little aloof.

- **App icon:** `Wyskr/AppIcon.icon`, with a light and a dark version. macOS makes the tinted and clear ones from them. Each version is drawn in `design/`, and the icon holds the cat and its background as separate 1024-pixel images exported from there.
- **Menu bar icon:** the same head and whiskers in one colour, which macOS sets to suit the menu bar. The cat is an outline with closed eyes when nothing is running, and solid with open eyes when a server is.
- **Not in either icon:** orange, a letter W, or a W-shaped mouth, because another cat app's icon already looks like that.
- **Inside the app:** SF Symbols.

## Voice

TBD

## Direction

Ali's feedback, written as rules for new work. Each rule has the date and what prompted it in brackets. When a newer rule replaces an older one, edit the old line.

- Give Wyskr a light brand on a native Mac look, and don't build a full brand with its own type and colours across the app. (December 25, 2026, choosing the brand at setup)
- Make the brand about a cat, shown as a face. (December 25, 2026, choosing the direction)
- Keep the cat realistic. Big round eyes, a pink nose, and thick whiskers look too cartoonish. (December 25, 2026, on the first drawing)
