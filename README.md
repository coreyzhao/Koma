# Koma

Koma reads English manga aloud on macOS 26. Text recognition and speech run on the Mac. No browser extension or account is required.

## Reading

1. Open a manga page in your browser, or click **Sample** in Koma.
2. Choose a voice and speed. Click the play icon beside **Voice** to hear a short sample. Click **Start reading**. If macOS asks, allow Koma under **System Settings > Privacy & Security > Screen & System Audio Recording** and reopen the app.
3. Drag a rectangle around the visible manga column. Leave tabs, menus, and sidebars outside it. Press Escape to cancel.
4. Follow the orange outline and yellow line. When the player says **Scroll for more**, scroll until the next bubbles are fully visible. Leave a little overlap. If the bottom row is cut off, keep that row in view until all its dialogue has been read.

The player has controls for replaying the visible dialogue, pausing, skipping a bubble, and stopping. **Stop** ends capture. Stop before changing tabs, since a new tab can replace the page inside the same window.

## Recognition

Koma looks for gutters between panels and groups nearby lines into bubbles. It reads panels from top to bottom and right to left. Small or stylized lettering, overlapping bubbles, and irregular layouts can cause mistakes. Zoom in or select a smaller area if the reader misses dialogue. Keep the browser window in place while scrolling.

Koma focuses on dialogue, thoughts and narration. It filters common sound effects, translated noise labels, recipe charts and chapter footers. It may miss unusual lettering or skip a short exclamation. Click the next bubble button to skip anything it reads by mistake.

## Voices

Heart is the default. Bella, Michael, and Emma are also available offline. Koma uses the timing information from Kokoro to follow the lines in each bubble. Very long bubbles and synthesis errors fall back to a macOS voice. You can also choose an installed Mac voice directly.

## Development

Build with Xcode 26 on an Apple silicon Mac running macOS 26. Use `make app` to build and locally sign `.build/Koma.app`. Use `make test` to check recognition, reading order, scroll overlap, audio and line timing.

The first build fetches the ONNX Runtime and eSpeak NG headers and copies the voice files and libraries from the installed Koma bundle. If building next to the supplied app, use `make app VOICE_SOURCE=../Koma.app/Contents`. The model and libraries stay outside Git.

The app includes [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) with phoneme duration output, [ONNX Runtime](https://github.com/microsoft/onnxruntime) and [eSpeak NG](https://github.com/espeak-ng/espeak-ng). See `Contents/Resources/Voice/Licenses` in the app bundle for their licenses and notices.
