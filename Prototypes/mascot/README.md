# Mascot prototype

The three.js prototype that the app's mascot was ported from.
Use it to try changes to the robot's shape, colors, and motion before porting them to Swift, because it renders without a Mac.

`index.html` holds the model, the inverted-pendulum simulation, and the per-state scripts.
The Swift port lives in `Something/Mascot*.swift` and `Something/BalanceSimulation.swift`.
Keep the constants in both places equal when you change one.
The entrance differs on purpose: the prototype drives in from the right, and the app pops up from behind the launcher's top edge, because the app shows the robot outside the launcher window.

## Render frames

The page loads three.js from `node_modules`, so serve this folder over HTTP.
`render.js` expects the server on port 8765 and needs Playwright with Chromium.

```bash
npm install
```

```bash
python3 -m http.server 8765
```

```bash
node render.js
```

`render.js` writes 60 PNG frames for each state into `frames/`.

## Render the app icon

`icon.html` draws the app icon, in which the robot peeks out from behind the search bar of the launcher.
It holds two drawings: the regular one, and a simpler one for 16 and 32 pixels, where the details of the regular one would blur.
Its robot repeats the head of `index.html`, so change both when the head changes.

With the same server running, the following command writes every size and `Contents.json` into `Something/Assets.xcassets/AppIcon.appiconset`:

```bash
node render-icon.js
```
