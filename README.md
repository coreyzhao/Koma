# Koma

Koma reads English manga aloud on macOS 26. Text recognition and speech run on the Mac using Vision and AVFoundation. No browser extension or account is required.

## Reading

1. Open a manga page in your browser, or click **Sample** in Koma.
2. Choose a voice and speed. Click **Start reading**. If macOS asks, allow Koma under **System Settings > Privacy & Security > Screen & System Audio Recording** and reopen the app.
3. Drag a rectangle around the visible manga column. Leave tabs, menus, and sidebars outside it. Press Escape to cancel.
4. Follow the orange outline and yellow line. When the player says **Scroll for more**, scroll until the next bubbles are fully visible. Leave a little overlap.

The player has controls for replaying the visible dialogue, pausing, skipping a bubble, and stopping. **Stop** ends capture. Stop before changing tabs, since a new tab can replace the page inside the same window.

## Recognition

Koma looks for gutters between panels and groups nearby lines into bubbles. It reads panels from top to bottom and right to left. Small or stylized lettering, overlapping bubbles, and irregular layouts can cause mistakes. Zoom in or select a smaller area if the reader misses dialogue. Keep the browser window in place while scrolling.

## Development

Build with Xcode 26 on macOS 26. There are no external packages. The Makefile builds and locally signs the app in `.build/Koma.app` with `make app`. Run `make test` for recognition, ordering, and scroll overlap checks against the included sample.
