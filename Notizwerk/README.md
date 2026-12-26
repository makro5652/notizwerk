# Notizwerk

SwiftUI and AppKit pilot for Apple Silicon. Open Package.swift in Xcode for source navigation. Build the signed local application from this folder with ./build.command. The script uses the adjacent Testmaterial directory for its bundled sample lesson. For an independent source copy, keep Notizwerk and Testmaterial as sibling folders. SwiftPM alone builds an executable without the microphone usage description or the sample lesson. Use the app bundle for normal operation.

Run ./Tests/check.command with Xcode and Python 3 available. It regenerates the sample worksheet, WAV, PNG and icon and runs the Swift integration checks in ../../work. Smoke tests use a unique empty library. They do not open the microphone or use the network. Test outputs include PDFs, assets and a preview of the transformed group.

- Model.swift holds the version 0.6 library, document history and serialized local storage.
- Canvas.swift, Transform.swift and Drawing.swift handle mouse input, selection, transformations, stroke fragments and audience rendering.
- Inline.swift and Editing.swift manage native text and cell editors inside the canvas. Word.swift and TableEditor.swift host formatting controls in the ribbon. Content.swift stores rich text and cell styles. Media.swift and Polygons.swift handle annotations and geometric recognition.
- Brushes.swift and BrushStudio.swift implement the studio brushes. BrushTexture.swift holds the curve through the recorded points, the paper grain and the soft dabs. Samples lie on a fixed grid along the stroke, and grain is fixed to the place where the stroke began. Brushes with grain or dabs are exported as images, all others as vectors. Laser.swift draws the fading laser trail. Erased pieces store their position in the original stroke, so their look does not change.
- LibraryWriter.swift writes Bibliothek.json in the unchanged format and re-encodes only modified pages. While working, only changes are appended to Aenderungen.jsonl. Its first line names the exact Bibliothek.json it belongs to. Every line has a checksum, reading stops at the first damaged one.
- Render.swift draws both native canvas items and PDF outputs.
- Import.swift, Lesson.swift, Extras.swift and Study.swift implement media, recovery, classroom and recognition features.
- Naming.swift holds the fields for names typed directly in the lists.
- AquaLayout.swift arranges the two Aqua designs and shares the floating bars with Compact.swift. Only "Revu" still uses the classic layout.
- UI.swift, Ribbon.swift, Controls.swift and Cards.swift define the native views.

- Mac.swift holds the AppKit side of what differs between the platforms. iPad/ holds the UIKit side: Kit.swift and Text.swift map the AppKit names used by the shared sources, Input.swift turns pencil and touches into canvas input, Tiles.swift draws the sheet as image tiles on background threads, App.swift has the entry point and file pickers. iPad/project.yml generates the Xcode project with xcodegen.

The source uses no external dependencies. Existing user data is under Application Support/Tafelwerk. Back up before making incompatible schema changes. New persisted fields currently use optional values for older files. Do not run two simultaneous builds against the same library.

- School.swift adds a native HTTPS client and printable snapshot exchange. Storage.swift implements the verified background copy into a fresh library directory. The default path stays unchanged for existing installations.
- ./Tests/course.command runs a temporary loopback server and native Swift client. It needs the sibling Notizwerk-Server project and Node 24 or later. It also tests migration with concurrent library changes.

- ./Tests/interface.command [folder] renders the real interface at several window sizes, sends input events to the canvas and prints drawing times. It runs its four parts side by side. The Mac-App workflow runs all three test scripts and builds the app on every push.
