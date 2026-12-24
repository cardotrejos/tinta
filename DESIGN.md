---
name: Tinta
description: Native e-paper editor for NOTE4 and NOTE4C.
colors:
  tinta-action: "rgb(70% 12.5% 8%)"
  accent-light: "rgb(73% 15% 10%)"
  accent-dark: "rgb(100% 44% 37%)"
  frame: "rgb(97.2% 97.2% 97.2%)"
  paper: "#FFFFFF"
  black: "#000000"
  print-yellow: "#FFFF00"
  print-red: "#FF0000"
typography:
  focus-heading:
    fontFamily: "Helvetica Neue"
    fontSize: "26px"
    fontWeight: 700
  priority:
    fontFamily: "Helvetica Neue"
    fontSize: "20px"
    fontWeight: 500
  print-label:
    fontFamily: "Menlo"
    fontSize: "13px"
    fontWeight: 700
  print-caption:
    fontFamily: "Georgia"
    fontSize: "26px"
    fontWeight: 700
  note-title:
    fontFamily: "Helvetica Neue"
    fontSize: "31px"
    fontWeight: 700
  note-message:
    fontFamily: "Georgia"
    fontSize: "40px"
    fontWeight: 700
rounded:
  thumbnail: "3pt"
  selection: "5pt"
  frame: "12pt"
spacing:
  thumbnail-inset: "3pt"
  label: "8pt"
  thumbnails: "10pt"
  frame: "12pt"
  mobile-margin: "20pt"
  tools: "21pt"
  columns: "30pt"
components:
  frame:
    backgroundColor: "{colors.frame}"
    rounded: "{rounded.frame}"
    padding: "{spacing.frame}"
  page:
    backgroundColor: "{colors.paper}"
    textColor: "{colors.black}"
    width: "400px"
    height: "300px"
  active-priority:
    backgroundColor: "{colors.black}"
    textColor: "{colors.paper}"
    typography: "{typography.priority}"
  print-label:
    typography: "{typography.print-label}"
    textColor: "{colors.black}"
  print-caption:
    typography: "{typography.print-caption}"
    textColor: "{colors.black}"
  thumbnail:
    width: "88pt"
    height: "66pt"
    rounded: "{rounded.thumbnail}"
  selected-thumbnail:
    rounded: "{rounded.selection}"
    padding: "{spacing.thumbnail-inset}"
  selected-duration:
    backgroundColor: "{colors.tinta-action}"
    textColor: "{colors.paper}"
  primary-button:
    backgroundColor: "{colors.tinta-action}"
    textColor: "{colors.paper}"
---
# Tinta design system

## Overview

**The paper comes first.** The page stays in the center of the workspace. A pale frame reveals its edges in a dark Mac window and on a white phone screen. SwiftUI keeps the destination, tools and transfer status outside the image.

Focus inverts one row to make a priority easy to find from across a desk. Almanac pairs a four-ink illustration with a title, edition number and caption. Switching from an editor preview to a USB readback keeps the page in place while its label and controls change.

- The page is 400 × 300 pixels with a 4:3 aspect ratio.
- Controls use native symbols and plain English.
- The action color belongs to the interface. The NOTE4C has four inks of its own.
- A source label and destination identify the image beside the page.

## Colors

### Primary

Dark action red (`tintaAction`) carries white text on the main button and selected duration. Text buttons and links use the current appearance’s accent, which is lighter in dark mode. [TintaApp.swift](Studio/App/TintaApp.swift) defines all three values.

### Neutral

The page stays white against a slightly darker frame. Help text and device information use the primary system color at 76% opacity. On the Mac, the canvas adds the secondary color at 7.8% opacity over the window background.

### Panel inks

[Panel](Kit/Sources/TintaKit/Pixels.swift) defines the RGB values and order. The NOTE4 supports black and white at 1 bit and 16 shades of gray at 4 bits, spaced 17 levels apart per channel. Focus uses 1 bit. The NOTE4C encodes black, white, yellow and red in that order at 2 bits. Switching app appearance leaves the palette intact.

## Typography

SwiftUI adapts interface text to each platform and the reader’s preferred text size. Group headings use `.headline`, the print name uses semibold `.title3` and hints use `.callout`. Timers, durations and edition numbers use monospaced digits.

The style table gives maximum sizes in canvas pixels. [Scene.swift](Kit/Sources/TintaKit/Scene.swift) and [Almanac.swift](Kit/Sources/TintaKit/Almanac.swift) shrink text in one-pixel steps. Paragraph baselines are the chosen type size plus four pixels apart. The two-line layout balances measured glyph widths and avoids leaving a single word on the last line when another break fits.

| Page | Element | Family and weight | Size |
| --- | --- | --- | --- |
| Focus | Heading and priorities | Helvetica Neue Bold and Medium | 18–26 px and 14–20 px |
| Almanac | Uppercase title and number | Menlo Bold | 10–13 px and fixed 13 px |
| Almanac | Caption | Georgia Bold | 16–26 px |
| Note | Title and message | Helvetica Neue Bold and Georgia Bold | 16–31 px and 18–40 px |

## Layout

Interface dimensions use points. Print dimensions use pixels. [PaperSurface](Studio/Preview/PaperSurface.swift) draws a single texture through ZeroKit and Metal and scales hit regions with the page.

- **Mac** — [Desktop](Studio/Workspace/Desktop.swift) places navigation on the left (175–244 pt, ideally 197 pt), the framed page in the center (up to 660 pt) and a 307 pt inspector on the right. The inspector keeps the status and main button visible as the tools scroll.
- **iPhone and iPad** — [Mobile](Studio/Workspace/Mobile.swift) stacks the page, source label, actions and editor in a column up to 650 pt wide with 20 pt side margins. At 860 pt or wider, with width at least equal to height and a non-accessibility text size, the view uses two columns with a 30 pt gap. The editor takes 40% of the width up to 355 pt.
- **Almanac** — The illustration fills the top 183 px. A 2 px black rule separates the image from its label. The caption is vertically centered in a 368 × 82 px area.

## Elevation and depth

[PrintBench](Studio/Preview/PrintBench.swift) separates the frame from the background with a 12% black shadow, a radius of 12 pt and a vertical offset of 7 pt. The texture stays flat. Entering or leaving a USB readback uses a 0.18-second `easeOut` transition. Reduce Motion disables it.

## Shapes

The page has square corners and a 0.6 pt inner black border at 12% opacity. The frame surrounds it with 12 pt of padding and continuous 12 pt corners. Text fields use SwiftUI’s rounded border. Quick duration choices use capsules.

## Components

**Navigation.** Focus, Almanac, Note and Photo appear in the same order in the iOS tabs and the Mac sidebar. The Mac groups them under Daily and Create.

**Focus.** Priority rows are spaced 43 px apart. [Blood](Engine/paint.blood) inverts the selected row and draws each checkbox. **Try timer** starts a local preview. The block length ranges from 1 to 90 minutes. Quick choices of 15, 25 and 45 minutes include a checkmark for the selected value and stack vertically when needed.

**Collection.** [PrintStrip](Studio/Workspace/PageTools.swift) centers the selected print in a horizontal strip of 88 × 66 pt thumbnails separated by 10 pt. A 2 pt accent border surrounds the selection with a 3 pt inset. Each button announces the title and position.

**Text and photo.** Priority fields grow from one to three lines, captions from two to five, and note messages from four to nine. **Fit** preserves the whole photo. **Fill** crops it around the center. **Dithering** uses dots of ink to recover shadow detail.

**USB readback.** After the Mac verifies the frame, the inspector replaces editing fields with device data. Buttons below the page control the physical display. **Refresh readback** retrieves another image. **Back to draft** restores the editor.

**Delivery.** [Studio](Studio/App/Studio.swift) enables the main button after the current draft renders successfully and the app is idle. The [Bluetooth sheet](Studio/Transport/Delivery.swift) shows the model and format before scanning. The percentage reports data transfer. **Refreshing the display…** follows, then **Page confirmed** on acknowledgment. **Delivery unconfirmed** keeps the reason visible and offers **Try again**.

## Interaction rules

- Preserve the light paper and 4:3 aspect ratio in both appearances.
- Show the model, format and source beside the page.
- Keep `hitTarget()` at least 44 × 44 pt on iOS and 20 × 21 pt on macOS.
- Label a local proof as a preview. Reserve the readback label for a page retrieved from a display.
- Use the hardware ink palette when rendering the page.
- Wait for the display’s acknowledgment before reporting delivery.
