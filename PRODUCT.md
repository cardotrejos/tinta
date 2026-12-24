# Tinta

## Platform

ios

Tinta also ships as a native macOS app for Apple Silicon, a command-line tool and firmware for two 400 × 300 e-paper displays.

## Stack

SwiftUI organizes the editor. ZeroKit presents the page through Metal. TintaKit prepares the content and verifies delivery. The same Blood code draws the timer on Apple Silicon and ESP32-S3. ESP-IDF connects the buttons, clock, storage, USB, Bluetooth and panel.

## Users

People who want one clear priority in view while working and a new illustration at the start of the day. Developers building their own displays can use the engine and protocol separately.

## Product Purpose

Set three priorities and a focus block on the NOTE4. Choose a print on the NOTE4C or let a new illustration and line arrive each morning. Both displays work after the app closes.

## Operating Context

A Mac can read a saved page over USB. Bluetooth starts on the display when the user asks for it. Transferring bytes and refreshing the panel are distinct steps. The four-ink panel takes about 20 seconds to change.

## Capabilities and Constraints

The NOTE4 uses 1 or 4 bits per pixel. Interactive focus uses 1 bit. The NOTE4C supports black, white, red and yellow. Identify whether each image is an editor preview or a live readback. Let users correct oversized content before sending.

## Brand Commitments

Keep the priorities high in contrast and the prints faithful to the four available inks. Use plain English, native symbols and a layout that puts the page first. The main action uses a dark red with white lettering.

## Evidence on Hand

The [focus page](docs/media/note4.png) and [daily print](docs/media/note4c.png) are digital frames read from the physical boards over USB. See the [hardware report](docs/hardware.md) for how we checked them.

## Product Principles

- Keep drafts local until the user sends them.
- Show the destination before changing the display.
- Distinguish selection, transfer, refresh and confirmation.
- Publish the examples while keeping board-specific data private.
