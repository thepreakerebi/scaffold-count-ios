# Scaffold Count (iOS demo)

An iPhone app that counts scaffold steel planks from one photo, entirely on the phone.

1. Take a photo of the plank ends, or pick one from the library.
2. Drag four corners around the stack. A magnifier shows the spot under your finger.
3. Get numbered boxes and a count. Tap a box to remove it, tap a missed plank to add it, undo, pinch to zoom, and share the marked photo.

The model is `PlankCounter.mlpackage` (6.6 MB) from [scaffold-plank-counter](https://github.com/thepreakerebi/scaffold-plank-counter): the YOLO11n plank detector with every counting step built in. No network is used.

## Run

Open `ScaffoldCount.xcodeproj` in Xcode 16 or later, pick an iPhone simulator or your phone, and press Run. iOS 18+. On a phone, set your team under Signing & Capabilities (a free Apple ID works).

## How the count works (`PlankDetector.swift`)

The app passes the model two things and reads back two:

- **In:** `photo`, the upright photo at any size, and `area`, the 4 marked corners in photo pixels (x1, y1, … x4, y4).
- **Out:** `count`, and `boxes`, with one row per plank (x_min, y_min, x_max, y_max in photo pixels). The first `count` rows are planks.

Every step runs inside the model, the same as in training and the Python pipeline:

1. Grey out everything outside the marked area and crop to it with a 3% margin.
2. Scale to 640 on the longer side and centre it on grey. Stretching it instead dropped accuracy badly on the staggered and top-view photos.
3. Run the detector and remove overlapping boxes (IoU 0.5).
4. Drop half-plank boxes that sit inside a more confident box, keep boxes centred in the area, and join side-by-side halves whose joined width is still about one plank.
5. Drop slivers narrower than half a plank, such as plank ends cut off by the photo's edge.

The app then numbers the planks column by column, top to bottom.

The model was also trained on loosely marked areas, which take in the top surface and side faces, so a careless mark doesn't add planks. Checked on the 5 test photos: 54 / 27 / 76 / 17 / 61 with tight marks and 56 / 27 / 76 / 17 / 61 with loose marks, against true counts of 54 / 27 / 76 / 18 / 60. The model was trained on these 5 photos, so this checks the app, not accuracy on new photos.

## Debug launch arguments

Debug builds only: `-selftest <file.json>` prints counts for a set of photos and quads; `-demo <photo> <x0,y0,…,x3,y3> [-result]` opens the Mark or Result screen directly.

## Structure

- `Session.swift`: app state, counting, tap-to-fix edits and undo
- `PlankDetector.swift`: model input and output, numbering order
- `HomeView.swift`, `MarkView.swift`, `ResultView.swift`: the three screens
- `ShareRenderer.swift`: the shared image with boxes and the count
- `Theme.swift`, `Components.swift`, `PlankArt.swift`: colours, buttons, drawings
