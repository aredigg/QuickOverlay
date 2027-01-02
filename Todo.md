# Todo

The work list for QuickOverlay. The plan behind it is in [Implementation.md](Implementation.md).

**Each item has three marks:**

> ☐ ☐ ☐ = **started**, **tests started**, **done**, in that order

Change ☐ to ☑ as the work moves on. When each mark is set is described in [Implementation.md, 22.1](Implementation.md#221-the-three-tick-marks).

- Codes such as T1 or E5 point to the catalogue in [Inspiration.md](Inspiration.md#6-catalogue-everything-worth-adding).
- Codes D1 to D13 point to the [decisions](Implementation.md#28-decisions).
- A phase starts when the one before it is agreed.

**Phases:**
[0 Groundwork](#phase-0-groundwork) ·
[1 Foundation](#phase-1-foundation) ·
[2 GoPro telemetry](#phase-2-gopro-telemetry) ·
[3 Drawing](#phase-3-drawing) ·
[4 First app](#phase-4-first-app) ·
[5 Fields, library and picture](#phase-5-fields-library-and-picture) ·
[6 Export](#phase-6-export) ·
[7 More data files](#phase-7-more-data-files) ·
[8 Time and timecode](#phase-8-time-and-timecode) ·
[9 Cleaning and calculated values](#phase-9-cleaning-and-calculated-values) ·
[10 All overlay items](#phase-10-all-overlay-items) ·
[11 Maps in 2D](#phase-11-maps-in-2d) ·
[12 Maps in 3D and globe](#phase-12-maps-in-3d-and-globe) ·
[13 Several sources](#phase-13-several-sources) ·
[14 More cameras](#phase-14-more-cameras) ·
[15 Templates and many files](#phase-15-templates-and-many-files) ·
[16 Release](#phase-16-release) ·
[Later](#later)

---

## Phase 0: Groundwork

- ☑ ☑ ☑ **0.1** Get answers to D4, D6, D7 and D9.
- ☑ ☑ ☑ **0.2** Install the Metal Toolchain. (D6)
- ☑ ☑ ☑ **0.3** Add a `.gitignore` for build output and personal Xcode files.
- ☑ ☑ ☑ **0.4** Create `Package.swift` with all modules, their allowed dependencies and the strict settings.
- ☑ ☑ ☑ **0.5** Create the Xcode project for the Mac app, for macOS 27 and newer.
- ☑ ☑ ☑ **0.6** Turn on the sandbox, with access only to chosen files and outgoing connections.
- ☑ ☑ ☑ **0.7** Add the formatter settings with all documentation rules on.
- ☑ ☑ ☑ **0.8** Make `ProjectChecks` find source files without the licence notice.
- ☑ ☑ ☑ **0.9** Make `ProjectChecks` find missing documentation, including private items, parameters and return values.
- ☑ ☑ ☑ **0.10** Make `ProjectChecks` find inline comments.
- ☑ ☑ ☑ **0.11** Make `ProjectChecks` find forbidden constructions and frameworks that are not Apple's.
- ☑ ☑ ☑ **0.12** Make `ProjectChecks` find declarations that nothing uses.
- ☑ ☑ ☑ **0.13** Make `ProjectChecks` find marks in this list that are set in the wrong order.
- ☑ ☑ ☑ **0.14** Find out if Metal code compiles in command line tests, and choose the test command.
- ☑ ☑ ☑ **0.15** Confirm that all shared modules build for iPhone.
- ☑ ☑ ☑ **0.16** Run every check on the empty project.
- ☑ ☑ ☑ **0.17** Give the app a version number that follows the phases and says "Pre-release" until 1.0.0.
- ☑ ☑ ☑ **0.18** Write a guide for developers, and take the build guide out of `README.md`.
- ☑ ☑ ☑ **0.19** Rename the guide for developers to `CONTRIBUTING.md`, the name that GitHub looks for.
- ☑ ☑ ☑ **0.20** Show the state after each finished phase on `production`, and explain how it differs from `development`.
- ☑ ☑ ☑ **0.21** Let `ProjectChecks` accept the version while something in an earlier phase is improved.
- ☑ ☑ ☑ **0.22** Add forms for reporting faults and ideas, and a template for pull requests, that point to `CONTRIBUTING.md`.

## Phase 1: Foundation

- ☑ ☑ ☑ **1.1** Build time in whole nanoseconds, with exact conversion to and from video time.
- ☑ ☑ ☑ **1.2** Build units and conversions for every measurement in the catalogue.
- ☑ ☑ ☑ **1.3** Show numbers, units and dates as the Mac's region expects.
- ☑ ☑ ☑ **1.4** Calculate distances and directions on the WGS 84 ellipsoid, checked against published values.
- ☑ ☑ ☑ **1.5** Build `SampleSeries` with fast lookup by time.
- ☑ ☑ ☑ **1.6** Calculate values between readings for numbers, directions, orientations, positions and steps. (C1)
- ☑ ☑ ☑ **1.7** Report long gaps as missing. (C1)
- ☑ ☑ ☑ **1.8** Store lowest and highest values in coarser steps for fast charts.
- ☑ ☑ ☑ **1.9** Build statistics that tolerate outliers.
- ☑ ☑ ☑ **1.10** Put clock, reading of files and network behind protocols, so that tests can replace them.
- ☑ ☑ ☑ **1.11** Give each module clear errors with understandable text.
- ☑ ☑ ☑ **1.12** Measure lookup in one million readings, and the other basic functions that must be fast.

## Phase 2: GoPro telemetry

- ☑ ☑ ☑ **2.1** Read the box structure of video files, with every length checked, also above 4 GB.
- ☑ ☑ ☑ **2.2** Read tracks, sample tables, timing and edit lists.
- ☑ ☑ ☑ **2.3** Read fragmented files.
- ☑ ☑ ☑ **2.4** Read file details: date, camera, codec, size, frame rate and position.
- ☑ ☑ ☑ **2.5** Make a test helper that creates small videos with known telemetry.
- ☑ ☑ ☑ **2.6** Read all GPMF value types and nested structures.
- ☑ ☑ ☑ **2.7** Read custom structures and compressed streams.
- ☑ ☑ ☑ **2.8** Apply scale, units and axis order.
- ☑ ☑ ☑ **2.9** Calculate the time of each reading from measured rates.
- ☑ ☑ ☑ **2.10** Read `GPS5` and `GPS9` with time, fix and DOP. (T1)
- ☑ ☑ ☑ **2.11** Read motion, orientation, camera, face, scene and sound streams. (T1)
- ☑ ☑ ☑ **2.12** Read settings and highlight marks from the file header. (T2)
- ☑ ☑ ☑ **2.13** Keep unknown streams. (T3)
- ☑ ☑ ☑ **2.14** Read saved raw GPMF files as well as videos.
- ☑ ☑ ☑ **2.15** Read all of GoPro's sample files correctly.
- ☑ ☑ ☑ **2.16** Break files in thousands of ways and confirm that nothing crashes or hangs.
- ☑ ☑ ☑ **2.17** Load several files at once, with progress and cancelling.
- ☑ ☑ ☑ **2.18** Confirm the result with a real HERO9 recording from you. (D5)
- ☑ ☑ ☑ **2.19** Measure the time for a ten-minute recording.

## Phase 3: Drawing

- ☑ ☑ ☑ **3.1** Make `ProjectChecks` check comments and documentation in Metal files.
- ☑ ☑ ☑ **3.2** Make warnings in Metal code stop the checks.
- ☑ ☑ ☑ **3.3** Build `DisplayList` with shapes, text, pictures, clipping and opacity.
- ☑ ☑ ☑ **3.4** Build the Metal 4 engine that turns a display list into a picture.
- ☑ ☑ ☑ **3.5** Draw panels, bars, rings, needles, circles and lines with smooth edges.
- ☑ ☑ ☑ **3.6** Draw areas and free shapes.
- ☑ ☑ ☑ **3.7** Draw text at its exact final size and reuse the letters.
- ☑ ☑ ☑ **3.8** Draw text that stays sharp when it turns or changes size.
- ☑ ☑ ☑ **3.9** Give all digits the same width. (L5)
- ☑ ☑ ☑ **3.10** Draw in linear light with wide colour and both kinds of transparency.
- ☑ ☑ ☑ **3.11** Move items by fractions of a pixel. (L8)
- ☑ ☑ ☑ **3.12** Build the first three styles: digits, dial and bar. (G1, G2, G3, G7)
- ☑ ☑ ☑ **3.13** Build picture tests with a small tolerance and a clear way to approve references.
- ☑ ☑ ☑ **3.14** Confirm that the same input always gives the same picture. (V1)
- ☑ ☑ ☑ **3.15** Measure the drawing time for twelve items in 3840×2160.
- ☑ ☑ ☑ **3.16** Get your approval of the pictures.
- ☑ ☑ ☑ **3.17** Draw pictures with their own colours, and emoji in texts.
- ☑ ☑ ☑ **3.18** Make `ProjectChecks` read the full type of pointers in Metal code.

## Phase 4: First app

- ☑ ☑ ☑ **4.1** Prepare all text for translation, with English first. (D8)
- ☑ ☑ ☑ **4.2** Build the main window and the menu bar.
- ☑ ☑ ☑ **4.3** Open, save and automatically save projects in the background.
- ☑ ☑ ☑ **4.4** Find videos again after they are moved.
- ☑ ☑ ☑ **4.5** Open one or several videos from the menu, a button, or by dropping files and folders. (O1, O2)
- ☑ ☑ ☑ **4.6** Recognise and join chapter files. (O3)
- ☑ ☑ ☑ **4.7** Show rotated, vertical and non-square pixel video correctly. (O4, O5)
- ☑ ☑ ☑ **4.8** Support video with varying frame rate. (O5)
- ☑ ☑ ☑ **4.9** Draw video and overlay together in one step. (V1)
- ☑ ☑ ☑ **4.10** Take all values from the exact time of the shown frame. (V2)
- ☑ ☑ ☑ **4.11** Play, pause, step, and change speed and direction. (V3)
- ☑ ☑ ☑ **4.12** Run drawing on its own thread, apart from the interface.
- ☑ ☑ ☑ **4.13** Show a moving speed dial on a GoPro video.
- ☑ ☑ ☑ **4.14** Confirm with numbered frames that none is wrong or missing in 4K at 60 frames/s with the overlay on.
- ☑ ☑ ☑ **4.15** Measure start-up time, opening time and memory.
- ☑ ☑ ☑ **4.16** Try large real recordings.
- ☑ ☑ ☑ **4.17** Allow thousands of open files, because a Mac app may normally keep only 256 open.
- ☑ ☑ ☑ **4.18** Get your wishes for the interface, now that there is an app to try. (D13)
- ☑ ☑ ☑ **4.19** Let the user remove recordings, change their order, and join or split them.
- ☑ ☑ ☑ **4.20** Keep the tests from saving each other's projects, because macOS can then hold up the app for ten seconds.
- ☑ ☑ ☑ **4.21** Keep an empty window open while files are being dropped on it, also if a saved project is opened meanwhile.
- ☑ ☑ ☑ **4.22** Run the tests inside the app one after the other, because they share one app and disturbed each other.
- ☑ ☑ ☑ **4.23** Make sure that a mistake of the Swift compiler cannot let tests pass that should fail.
- ☑ ☑ ☑ **4.24** Show the right picture during a pause in a recording, also when it is played backwards.
- ☑ ☑ ☑ **4.25** Show the selected recording in the window.
- ☑ ☑ ☑ **4.26** Draw video with less power, by not preparing the same memory again for each picture.
- ☑ ☑ ☑ **4.27** Go on with the next recording when one has ended, because the list tells the order.
- ☑ ☑ ☑ **4.28** Explain it if a video can no longer be read while it is played, for example because its disk was removed.
- ☑ ☑ ☑ **4.29** Let go of the videos when the user ejects their disk, because macOS cannot eject it otherwise.
- ☑ ☑ ☑ **4.30** Show a video as soon as its structure is known, and read its telemetry while it can be watched already. From a slow disk, everything together takes eight seconds for an hour.
- ☑ ☑ ☑ **4.31** Let the player prepare the next pictures while a video stands still, so that it plays at once. From a slow disk, it takes a second now, and up to 2.8.
- ☑ ☑ ☑ **4.32** Do not let wrong GPS readings decide how far the scale of the speed dial reaches. One real recording claims 1,802 km/h.
- ☑ ☑ ☑ **4.33** Read ahead of the player at high speeds and backwards, because it pauses for 1 to 3 seconds again and again if the disk is slow.

## Phase 5: Fields, library and picture

- ☑ ☑ ☑ **5.1** Build the window layout with parts that can be hidden and resized.
- ☑ ☑ ☑ **5.2** Build the metadata field.
- ☑ ☑ ☑ **5.3** Build the GPS summary field.
- ☑ ☑ ☑ **5.4** Add the small map in the GPS summary, following D2, only after permission.
- ☑ ☑ ☑ **5.5** Build the current values field, which follows the shown frame.
- ☑ ☑ ☑ **5.6** Build `ItemCatalog` with all 17 classes.
- ☑ ☑ ☑ **5.7** Build the library with one field for each class and one subfield for each item.
- ☑ ☑ ☑ **5.8** Show which items the loaded data can fill. (H4)
- ☑ ☑ ☑ **5.9** Drag items from the library to the picture. (P1)
- ☑ ☑ ☑ **5.10** Add items by double-click, Return or button. (P2)
- ☑ ☑ ☑ **5.11** Place items freely, with snapping and guides. (P3, P6, P9)
- ☑ ☑ ☑ **5.12** Place items on a grid. (P4)
- ☑ ☑ ☑ **5.13** Place items in the nine set positions, neatly stacked. (P5)
- ☑ ☑ ☑ **5.14** Change placement mode without moving the item.
- ☑ ☑ ☑ **5.15** Adapt the layout when the picture changes shape. (P10)
- ☑ ☑ ☑ **5.16** Remove, duplicate, lock, hide and order items. (P7)
- ☑ ☑ ☑ **5.17** Move items in small steps with the arrow keys. (P8)
- ☑ ☑ ☑ **5.18** Undo and redo every change, with clear names. (P11)
- ☑ ☑ ☑ **5.19** Build the settings panel, which shows only relevant settings, and the number of cells of the grid. (H5)
- ☑ ☑ ☑ **5.20** Choose fonts from a list that shows each in its own look. (L4)
- ☑ ☑ ☑ **5.21** Build the timeline with the parts of the video, sources and zoom.
- ☑ ☑ ☑ **5.22** Play in full screen and in a second window. (V4, V5)
- ☐ ☐ ☐ **5.23** Show the overlay alone on a checked background. (V6)
- ☐ ☐ ☐ **5.24** Make everything on the picture work with VoiceOver and keyboard.
- ☐ ☐ ☐ **5.25** Test the main tasks from start to finish.
- ☐ ☐ ☐ **5.26** Compare every screen with Apple's guidelines.
- ☐ ☐ ☐ **5.27** Choose the accent colour, and dark or light panels. (L12, D12)
- ☑ ☑ ☑ **5.28** Stop at the end of each recording, instead of playing the next one by itself. (D13)
- ☑ ☑ ☑ **5.29** Remember in the project which recording was seen, and where each one stood. (D13)
- ☑ ☑ ☑ **5.30** Change numbers only as often as people can read them: speed 4 times a second, sports times at least 10 times. (L11, D13)
- ☑ ☑ ☑ **5.31** Show gauges at 0 where data is missing, also if a recording has none at all. (D13)
- ☑ ☑ ☑ **5.32** Keep Xcode from adding entries of its own to the text catalogues when it builds the app.
- ☐ ☐ ☐ **5.33** Find out why the test that drags the slider once waited forever. It was fine in 80 further trials. Perhaps it was the same as with the fonts in 5.20.
- ☐ ☐ ☐ **5.34** Find out why a locked project once asked a question when it was closed. It was fine in 133 further trials. The test now tells what the question was.
- ☐ ☐ ☐ **5.35** Add an item by clicking its value in the field "Now".
- ☐ ☐ ☐ **5.36** Resize and rotate items with the mouse. (P7)
- ☐ ☐ ☐ **5.37** Group, align and distribute items. (P7)
- ☑ ☑ ☑ **5.38** Mark the part to export on the timeline and with the keys I and O, and play it again and again. (V7)
- ☑ ☑ ☑ **5.39** Let a click on the video only count its own keys. Until now, the app asked the keyboard, so a test waited forever if somebody held Shift at that moment.

## Phase 6: Export

- ☑ ☑ ☑ **6.1** Get an answer to D3.
- ☐ ☐ ☐ **6.2** Read, draw and encode at the same time, with a limited queue.
- ☐ ☐ ☐ **6.3** Export transparent ProRes 4444. (E1)
- ☐ ☐ ☐ **6.4** Export transparent HEVC. (E2)
- ☐ ☐ ☐ **6.5** Export on a green, blue or black background. (E3)
- ☐ ☐ ☐ **6.6** Export a transparent picture sequence. (E4)
- ☐ ☐ ☐ **6.7** Export burned-in HEVC, H.264 and ProRes. (E5)
- ☐ ☐ ☐ **6.8** Export the overlay as a separate file or as a second track, following D3. (E6)
- ☐ ☐ ☐ **6.9** Copy sound unchanged. (E7)
- ☐ ☐ ☐ **6.10** Support HDR and 10-bit video. (O6)
- ☐ ☐ ☐ **6.11** Keep date, place and camera details. (E11)
- ☐ ☐ ☐ **6.12** Export from data alone, without video. (O7)
- ☐ ☐ ☐ **6.13** Export a chosen part of the video. (E10)
- ☐ ☐ ☐ **6.14** Save the shown frame as a picture. (V8)
- ☐ ☐ ☐ **6.15** Try `AVAssetWritingPlanner` in a small experiment before relying on it.
- ☐ ☐ ☐ **6.16** Continue an interrupted export. (E9)
- ☐ ☐ ☐ **6.17** Build the export queue. (E8)
- ☐ ☐ ☐ **6.18** Check missing data, disk space and overwriting before an export starts, with a disk that tests can fill.
- ☐ ☐ ☐ **6.19** Check every finished file by opening it again.
- ☐ ☐ ☐ **6.20** Remove temporary files after cancelling.
- ☐ ☐ ☐ **6.21** Confirm that exported frames equal the preview.
- ☐ ☐ ☐ **6.22** Measure the export speed of each format.
- ☐ ☐ ☐ **6.23** Try the files in QuickTime Player and in the editing programs you use.
- ☐ ☐ ☐ **6.24** Add `SECURITY.md`, so that security faults can be reported privately.
- ☐ ☐ ☐ **6.25** Look for borders around soft edges in compressed files with straight transparency, and continue the colours past the edges if there are any.
- ☐ ☐ ☐ **6.26** Compare ways to enlarge a video in an export, so that it stays as sharp as possible.
- ☐ ☐ ☐ **6.27** Refuse to eject a disk while an export writes to it or reads from it, and say why.

## Phase 7: More data files

- ☑ ☑ ☑ **7.1** Get an answer to D1.
- ☐ ☐ ☐ **7.2** Recognise file types by content.
- ☐ ☐ ☐ **7.3** Read GPX with its common extensions. (S1)
- ☐ ☐ ☐ **7.4** Read TCX. (S2)
- ☐ ☐ ☐ **7.5** Read KML and KMZ. (S3)
- ☐ ☐ ☐ **7.6** Read GeoJSON. (S4)
- ☐ ☐ ☐ **7.7** Read CSV and TSV, and recognise columns and units. (S5)
- ☐ ☐ ☐ **7.8** Let the user correct columns and units. (S5)
- ☐ ☐ ☐ **7.9** Read NMEA 0183. (S6)
- ☐ ☐ ☐ **7.10** Read IGC. (S7)
- ☐ ☐ ☐ **7.11** Read VBO. (S8)
- ☐ ☐ ☐ **7.12** Read all known forms of DJI `.SRT` files. (S9)
- ☐ ☐ ☐ **7.13** Read DJI subtitles stored inside the video. (T4)
- ☐ ☐ ☐ **7.14** Use another video only for its data. (S10)
- ☐ ☐ ☐ **7.15** Describe FIT from independent sources, with the source of each fact and a log of what was read. (S11)
- ☐ ☐ ☐ **7.16** Write the FIT reader in a session that sees only this description. (S11)
- ☐ ☐ ☐ **7.17** Confirm each FIT value with a GPX file of the same ride. (S11, D5)
- ☐ ☐ ☐ **7.18** Write GPX with extensions, fix and DOP. (E13)
- ☐ ☐ ☐ **7.19** Write TCX, KML, KMZ, GeoJSON and CSV. (E13)
- ☐ ☐ ☐ **7.20** Write values as subtitles. (E14)
- ☐ ☐ ☐ **7.21** Choose how many points a second are exported. (E15)
- ☐ ☐ ☐ **7.22** Ignore external references in XML files.
- ☐ ☐ ☐ **7.23** Test each format there and back.
- ☐ ☐ ☐ **7.24** Test each reader with damaged files.
- ☐ ☐ ☐ **7.25** Read real files from Bosch's bike app. (D5)
- ☑ ☑ ☑ **7.26** Find out what the files of Bosch's older bike app hold, from your real ones. (D5)
- ☑ ☑ ☑ **7.27** Find out what the files from Strava hold, from your real ones. (D5)

## Phase 8: Time and timecode

- ☐ ☐ ☐ **8.1** Build `ClockMapping` with shift and speed.
- ☐ ☐ ☐ **8.2** Match by clock. (Y1)
- ☐ ☐ ☐ **8.3** Find and repair wrong time zones. (Y5)
- ☐ ☐ ☐ **8.4** Match by comparing speed. (Y2)
- ☐ ☐ ☐ **8.5** Match by turning, G-force, altitude and engine speed. (Y3)
- ☐ ☐ ☐ **8.6** Match two cameras by motion sensors and sound. (Y4)
- ☐ ☐ ☐ **8.7** Show method and confidence, and ask when the result is unclear. (Y6)
- ☐ ☐ ☐ **8.8** Match by hand on the timeline, down to one frame. (Y7)
- ☐ ☐ ☐ **8.9** Correct speed with two matched moments. (Y8)
- ☐ ☐ ☐ **8.10** Handle data that starts before or after the video. (Y9)
- ☐ ☐ ☐ **8.11** Show the route on a map beside the video while matching. (H7)
- ☐ ☐ ☐ **8.12** Support time-lapse, TimeWarp and slow motion. (O8)
- ☐ ☐ ☐ **8.13** Read timecode, including drop-frame. (K1)
- ☐ ☐ ☐ **8.14** Set, shift and restart timecode. (K2)
- ☐ ☐ ☐ **8.15** Create timecode from GPS time, file date, a typed value or another clip. (K3)
- ☐ ☐ ☐ **8.16** Continue timecode across chapter files. (K4)
- ☐ ☐ ☐ **8.17** Save changed timecode to a copy without re-encoding. (K5)
- ☐ ☐ ☐ **8.18** Add a timecode track to a copy that has none. (K5)
- ☐ ☐ ☐ **8.19** Write timecode into every `.mov` export. (K6)
- ☐ ☐ ☐ **8.20** Compare original and copy, and confirm that only the timecode differs.
- ☐ ☐ ☐ **8.21** Test matching with known shifts, different rates and noise.
- ☐ ☐ ☐ **8.22** Confirm the matching with your videos, bike rides and Strava activities from the same days. (D5)

## Phase 9: Cleaning and calculated values

- ☐ ☐ ☐ **9.1** Calculate an expected error for each GPS point.
- ☐ ☐ ☐ **9.2** Show a GPS quality grade with plain advice. (C4)
- ☐ ☐ ☐ **9.3** Filter by fix, DOP, impossible speed and area. (C2)
- ☐ ☐ ☐ **9.4** Smooth values without delay. (C3)
- ☐ ☐ ☐ **9.5** Correct altitude to sea level for older GoPro cameras, once the licence of the height grid is confirmed. (C5)
- ☐ ☐ ☐ **9.6** Change sensor axes for unusual mounting. (C6)
- ☐ ☐ ☐ **9.7** Calculate speed, distance, course, slope, vertical speed, gain and loss. (C7)
- ☐ ☐ ☐ **9.8** Calculate G-force and lean angle from GPS. (C8)
- ☐ ☐ ☐ **9.9** Calculate pace, averages, highest values and moving time. (C9)
- ☐ ☐ ☐ **9.10** Calculate distance and direction to the start. (C10)
- ☐ ☐ ☐ **9.11** Calculate zones and power for body weight. (C11)
- ☐ ☐ ☐ **9.12** Stop numbers from flickering between two values. (C12)
- ☐ ☐ ☐ **9.13** Find laps and sectors automatically, or set them by hand.
- ☐ ☐ ☐ **9.14** Calculate lap times between GPS points.
- ☐ ☐ ☐ **9.15** Export one lap, or one file for each lap. (E10)
- ☐ ☐ ☐ **9.16** Hide chosen places in all items and exports. (H1)
- ☐ ☐ ☐ **9.17** Hide the start and end of a route. (H2)
- ☐ ☐ ☐ **9.18** Remind about privacy before the first export that shows positions.
- ☐ ☐ ☐ **9.19** Set the final limits from real recordings.
- ☐ ☐ ☐ **9.20** Find out why the speed of a HERO9 is about 5 % lower than that of the wheel, and whether it can be corrected.

## Phase 10: All overlay items

**Styles**

- ☐ ☐ ☐ **10.1** Build arc, ring and segments. (G4, G5)
- ☐ ☐ ☐ **10.2** Build bars with zones, and bars that stand upright. (G6)
- ☐ ☐ ☐ **10.3** Build the moving tape. (G8)
- ☐ ☐ ☐ **10.4** Build the marker along an arc and the corner gauge. (G9, G10)
- ☐ ☐ ☐ **10.5** Build tilt and protractor. (G11)
- ☐ ☐ ☐ **10.6** Build the short trace and the charts. (G12, G13)
- ☐ ☐ ☐ **10.7** Build lamp, colour tile and statistics. (G14, G15, G16)
- ☐ ☐ ☐ **10.8** Build gauges from the user's own pictures. (G17)

**Classes**

- ☐ ☐ ☐ **10.9** Complete the class Speed.
- ☐ ☐ ☐ **10.10** Complete the class Distance.
- ☐ ☐ ☐ **10.11** Complete the class Height.
- ☐ ☐ ☐ **10.12** Complete the class Position.
- ☐ ☐ ☐ **10.13** Complete the class Direction.
- ☐ ☐ ☐ **10.14** Complete the class Motion.
- ☐ ☐ ☐ **10.15** Complete the class Time, with timecode. (K7)
- ☐ ☐ ☐ **10.16** Complete the class Body.
- ☐ ☐ ☐ **10.17** Complete the class Vehicle.
- ☐ ☐ ☐ **10.18** Complete the class Aircraft and drone.
- ☐ ☐ ☐ **10.19** Complete the class Water and wind.
- ☐ ☐ ☐ **10.20** Complete the class Camera.
- ☐ ☐ ☐ **10.21** Complete the class Laps.
- ☐ ☐ ☐ **10.22** Complete the class Charts.
- ☐ ☐ ☐ **10.23** Complete the class Text and pictures, with video in picture. (O9)
- ☐ ☐ ☐ **10.24** Complete the class Custom, for unknown streams and columns. (T3)

**Look**

- ☐ ☐ ☐ **10.25** Design matching families. (L1)
- ☐ ☐ ☐ **10.26** Set colours for the project, with exceptions for single items. (L2)
- ☐ ☐ ☐ **10.27** Let colour follow the value, with a warning level. (L3)
- ☐ ☐ ☐ **10.28** Add outline, shadow, panel, blur, gradient and opacity. (L6)
- ☐ ☐ ☐ **10.29** Add fades and a time range for each item. (L7)
- ☐ ☐ ☐ **10.30** Add the choices for missing data. (L9)
- ☐ ☐ ☐ **10.31** Choose ranges and tick marks from the data. (L10)
- ☐ ☐ ☐ **10.32** Draw our own icons for all items.
- ☐ ☐ ☐ **10.33** Test every style with suitable measurements, missing data and extreme values.
- ☐ ☐ ☐ **10.34** Confirm that text never overlaps or leaves its item.
- ☐ ☐ ☐ **10.35** Get your approval of each class.
- ☐ ☐ ☐ **10.36** Mirror gauges for languages that are written from right to left.
- ☐ ☐ ☐ **10.37** Build variants of the gauges that look like real instruments. (L13, D12)

## Phase 11: Maps in 2D

- ☐ ☐ ☐ **11.1** Read the terms of every map source again, and confirm that each covers the whole world. (D10)
- ☐ ☐ ☐ **11.2** Build map projection and route shapes.
- ☐ ☐ ☐ **11.3** Draw the route without a map. (N1)
- ☐ ☐ ☐ **11.4** Read vector map tiles.
- ☐ ☐ ☐ **11.5** Read imported map files (PMTiles). (N12)
- ☐ ☐ ☐ **11.6** Build `TileStore` with memory, disk and size limits.
- ☐ ☐ ☐ **11.7** Fetch from OpenFreeMap within its limits.
- ☐ ☐ ☐ **11.8** Explain map requests and ask before the first one. (H3)
- ☐ ☐ ☐ **11.9** Draw land, water, roads and buildings.
- ☐ ☐ ☐ **11.10** Place labels upright and without collisions. (N10)
- ☐ ☐ ☐ **11.11** Design five map styles. (N7)
- ☐ ☐ ☐ **11.12** Follow the position, or show the whole route. (N2, N3)
- ☐ ☐ ☐ **11.13** Turn the map to north or to the direction of travel. (N4)
- ☐ ☐ ☐ **11.14** Draw travelled and remaining route differently. (N5)
- ☐ ☐ ☐ **11.15** Colour the route by any measurement. (N6)
- ☐ ☐ ☐ **11.16** Choose shape, opacity and faded edges. (N8)
- ☐ ☐ ☐ **11.17** Let zoom follow speed. (N9)
- ☐ ☐ ☐ **11.18** Show finish line and sectors. (N11)
- ☐ ☐ ☐ **11.19** Use the user's own map server. (N13)
- ☐ ☐ ☐ **11.20** Draw map credit automatically and offer it as text. (N14)
- ☐ ☐ ☐ **11.21** Fetch and check all tiles before an export.
- ☐ ☐ ☐ **11.22** Download small areas for offline use, within the limits.
- ☐ ☐ ☐ **11.23** Confirm that privacy zones apply to every map.
- ☐ ☐ ☐ **11.24** Export with maps while offline.
- ☐ ☐ ☐ **11.25** Measure drawing time for maps.
- ☐ ☐ ☐ **11.26** Stop downloads that are larger than any piece of a map should be.

## Phase 12: Maps in 3D and globe

- ☐ ☐ ☐ **12.1** Fetch terrain heights and collect their credits.
- ☐ ☐ ☐ **12.2** Draw terrain with more detail near the camera. (Q1)
- ☐ ☐ ☐ **12.3** Lay the map over the terrain.
- ☐ ☐ ☐ **12.4** Light the terrain from the sun's true position. (Q1, Q7)
- ☐ ☐ ☐ **12.5** Draw the route on the ground or as a ribbon at its real height. (Q3)
- ☐ ☐ ☐ **12.6** Move the camera smoothly along a path calculated in advance. (Q2)
- ☐ ☐ ☐ **12.7** Draw buildings in 3D. (Q4)
- ☐ ☐ ☐ **12.8** Replace poor GPS altitude with terrain height. (C13)
- ☐ ☐ ☐ **12.9** Prepare the Natural Earth data for the app.
- ☐ ☐ ☐ **12.10** Draw the globe with land, borders, day and night, and atmosphere. (Q5)
- ☐ ☐ ☐ **12.11** Keep positions steady when zoomed in close.
- ☐ ☐ ☐ **12.12** Fly from the globe down to the route. (Q6)
- ☐ ☐ ☐ **12.13** Measure drawing time for terrain and globe.
- ☐ ☐ ☐ **12.14** Get your approval of terrain and globe.

## Phase 13: Several sources

- ☐ ☐ ☐ **13.1** Choose a source for each item. (M1)
- ☐ ☐ ☐ **13.2** Show several dots and routes on one map. (M2)
- ☐ ☐ ☐ **13.3** Show several sources in one chart or gauge. (M3)
- ☐ ☐ ☐ **13.4** Prefer one source for each measurement. (M5)
- ☐ ☐ ☐ **13.5** Fill gaps from another source. (M4)
- ☐ ☐ ☐ **13.6** Warn when sources followed different routes. (M7)
- ☐ ☐ ☐ **13.7** Merge positions with the chosen filter. (M6)
- ☐ ☐ ☐ **13.8** Show the expected error and which receiver contributed. (M6)
- ☐ ☐ ☐ **13.9** Calculate distance and time gap between two sources. (M8)
- ☐ ☐ ☐ **13.10** Turn the simulation into automatic tests, also with wrong quality figures.
- ☐ ☐ ☐ **13.11** Try merging the HERO9's GPS with the file from the iPhone app. (D5)
- ☐ ☐ ☐ **13.12** Export merged data.

## Phase 14: More cameras

- ☐ ☐ ☐ **14.1** Read DJI's `djmd` data. (T5)
- ☐ ☐ ☐ **14.2** Read CAMM. (T7)
- ☐ ☐ ☐ **14.3** Read Insta360. (T6)
- ☐ ☐ ☐ **14.4** Read phone videos. (T9)
- ☐ ☐ ☐ **14.5** Read Sony and Canon MP4. (T8)
- ☐ ☐ ☐ **14.6** Read dashcams, the most common type first. (T10)
- ☐ ☐ ☐ **14.7** Read Autel subtitle files. (S13)
- ☐ ☐ ☐ **14.8** Read dive logs. (S12)
- ☐ ☐ ☐ **14.9** Keep the camera's telemetry track in exported video. (E12)
- ☐ ☐ ☐ **14.10** Show which cameras are confirmed and which are not.
- ☐ ☐ ☐ **14.11** Test each reader with damaged files.

## Phase 15: Templates and many files

- ☐ ☐ ☐ **15.1** Save, share and import templates without personal data. (B2)
- ☐ ☐ ☐ **15.2** Design ready templates for common activities. (B1)
- ☐ ☐ ☐ **15.3** Preview templates with the user's own data. (B3)
- ☐ ☐ ☐ **15.4** Build the quick start: video, template, export. (B6)
- ☐ ☐ ☐ **15.5** Apply one layout to many videos. (B4)
- ☐ ☐ ☐ **15.6** Share one data file between many clips. (B5)
- ☐ ☐ ☐ **15.7** Add a demo project with made-up data. (O10)
- ☐ ☐ ☐ **15.8** Write short help for common problems. (H6)
- ☐ ☐ ☐ **15.9** Review the wording of every message.
- ☐ ☐ ☐ **15.10** Let a new user make an overlay without help.

## Phase 16: Release

- ☐ ☐ ☐ **16.1** Read all licences and map terms again.
- ☐ ☐ ☐ **16.2** Complete `Notices.md`.
- ☐ ☐ ☐ **16.3** Run all checks, tests and measurements on a fresh copy of the project.
- ☐ ☐ ☐ **16.4** Review the safety of every file reader.
- ☐ ☐ ☐ **16.5** Review accessibility.
- ☐ ☐ ☐ **16.6** Design the app icon.
- ☐ ☐ ☐ **16.7** Review all English text, and confirm that every text can be translated. (D8)
- ☐ ☐ ☐ **16.8** Update `README.md` with real pictures and the final installation guide.
- ☐ ☐ ☐ **16.9** Sign the app and have it checked by Apple, for download from GitHub. (D4)
- ☐ ☐ ☐ **16.10** Install and try the app on another Mac.
- ☐ ☐ ☐ **16.11** List what remains for iPhone and iPad.
- ☐ ☐ ☐ **16.12** Show alpha, beta, release candidate or release behind the version number. (D11)
- ☐ ☐ ☐ **16.13** Publish 1.0.0a, 1.0.0b, 1.0.0rc and 1.0.0, each when you approve.

## Later

Ideas kept for after version 1.0. They get marks when they are planned.

- **Video:** GoPro's small companion files while editing (O11), 360° video (O12), photos along the route (O13)
- **Data:** Apple Health (S14), drone flight logs (S15), MoTeC and AiM logs (S16), time in the air (C14)
- **Matching:** movement in the picture against G-force (Y10)
- **Maps:** satellite pictures in exports (Q8), map services for single countries (D10)
- **Export:** After Effects data (E16), markers for editing programs (E17)
- **App:** library of all recordings (H8), command line version (H10), more languages (D8), Mac App Store (D4)
