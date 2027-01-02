# Implementation

This is the plan for QuickOverlay, a Mac app that makes telemetry and map overlays for video from GoPro and similar cameras. It describes how the app is built, the limits that apply, and the guidelines for the code.

- Where the ideas come from: [Inspiration.md](Inspiration.md). Its catalogue numbers, such as T1 or E5, are used below.
- The work list: [Todo.md](Todo.md)

**Status:** 25 December 2026. Phases 0 to 3 are done, and phase 4 has begun. No question is open.

**Contents**

| | | |
|---|---|---|
| [1. What the app does](#1-what-the-app-does) | [11. Overlay items](#11-overlay-items) | [21. Documentation](#21-documentation) |
| [2. Rules that always apply](#2-rules-that-always-apply) | [12. Drawing](#12-drawing) | [22. Working method](#22-working-method) |
| [3. What was tested first](#3-what-was-tested-first) | [13. Maps](#13-maps) | [23. Licences](#23-licences) |
| [4. Structure](#4-structure) | [14. Preview and playback](#14-preview-and-playback) | [24. Safety and privacy](#24-safety-and-privacy) |
| [5. Main objects](#5-main-objects) | [15. Export](#15-export) | [25. iPhone and iPad](#25-iphone-and-ipad) |
| [6. Telemetry model](#6-telemetry-model) | [16. The window](#16-the-window) | [26. Phases](#26-phases) |
| [7. Reading files](#7-reading-files) | [17. Project files](#17-project-files) | [27. Risks](#27-risks) |
| [8. Time and timecode](#8-time-and-timecode) | [18. Concurrency](#18-concurrency) | [28. Decisions](#28-decisions) |
| [9. Cleaning and calculated values](#9-cleaning-and-calculated-values) | [19. Speed goals](#19-speed-goals) | [29. Sources](#29-sources) |
| [10. Several sources](#10-several-sources) | [20. Tests](#20-tests) | |

---

## 1. What the app does

1. Opens one or more MPEG-4 videos.
2. Reads the telemetry stored inside them: GPS, motion, camera settings and everything else that can be found.
3. Reads GPX and similar files, and other videos used only for their data.
4. Matches telemetry to the video in time, and adjusts or recreates the video's timecode.
5. Shows gauges, text, charts, 2D maps, 3D maps and a globe on top of the video.
6. Shows several data sources separately, together in one item, or merged into one better source.
7. Plays the result without creating a file.
8. Exports a transparent overlay, a finished video with the overlay burned in, or the two kept separate.
9. Exports GPX and similar data files.

**Not part of version 1.0:** an iPhone or iPad version, stitching of 360° video, video editing beyond choosing a part to export, and direct download from sports services.

---

## 2. Rules that always apply

| No. | Rule | In practice |
|---|---|---|
| 1 | macOS 27 or newer only | No `#available`, no code for older systems, no deprecated functions |
| 2 | Swift 6.4 or newer | Language mode 6, every upcoming feature that the compiler offers, strict memory safety, warnings treated as errors |
| 3 | Only frameworks that Apple ships | No packages, copied binaries, ffmpeg or Python. This also covers build tools. |
| 4 | Object-oriented | Each type has one job, hides its data, and is reached through a protocol when there are several kinds of it |
| 5 | Tests first | The failing test is written before the code |
| 6 | Every test has a purpose | Its documentation says which fault it catches. A test that cannot name one is not written. |
| 7 | Everything is documented | Above the declaration, in the format of [section 21](#21-documentation) |
| 8 | No inline comments | Unclear code is rewritten, or explained in the documentation above |
| 9 | Licence notice in every source file | The short form of the MPL 2.0 at the top |
| 10 | Performance over convenience | If a harder design is measurably faster, it is chosen. Measure before and after. |
| 11 | No shortcuts | No temporary solutions, silenced warnings, forced unwraps, `try!` or `@unchecked Sendable` |
| 12 | Ask when unsure | Open questions go to section 28. They are not settled by guessing. |
| 13 | Apple's Human Interface Guidelines | For layout, menus, keyboard, dragging, accessibility and wording |
| 14 | Ready for iPhone and iPad | All shared code must build for iOS at the end of every phase |
| 15 | Original videos are never changed | Changes are written to a copy |
| 16 | Private by default | Nothing leaves the Mac except map requests that the user has allowed |

**Use new Swift features where they help.** They must make code clearer, safer or faster.

| Feature | Where it is used |
|---|---|
| `RawSpan` with checked loads, `Span`, `InlineArray` | Reading binary formats without unsafe pointers |
| `UniqueArray`, `UniqueBox` | Large sample buffers without hidden copies |
| Actors, `@concurrent`, task groups | Reading, analysis, map loading and export in parallel |
| `async` in `defer`, cancellation shields | Closing files and removing half-finished exports, also after cancelling |
| Typed errors | Each module states exactly how it can fail |
| `@inlinable` | Generic code that other modules call for every value. Measured: up to twice as fast. |
| `Mutex`, `Atomic` | Small shared values where an actor would be too slow |
| `@Observable` and observation sequences | The interface follows the project without manual updates |
| `CVReadOnlyPixelBuffer` | Decoded video frames that several threads read at the same time, without copying them |
| `AVAssetWritingPlanner` (macOS 27) | Exports that can continue after an interruption |
| Metal 4 | All drawing |
| Swift Testing | All tests except interface tests |

---

## 3. What was tested first

These experiments were run on 23 December 2026 with macOS 27.3, Xcode 27.3 and Swift 6.4.4 on an Apple M4 with 16 GB of memory. The test clips were small or artificial unless something else is stated.

| Question | Result | What it means |
|---|---|---|
| Does Apple's AVFoundation show GoPro telemetry? | **No.** The telemetry track was missing in all 11 GoPro files tried. | The app reads the file structure itself (7.1) |
| Can we read it ourselves? | Yes, in 8 of 8 GoPro files | The design works |
| Does AVFoundation show DJI's data track? | Yes, in an Osmo Action 5 file. Drone, dashcam and phone files showed video only. | Our own reader is used for every camera |
| Can timecode be changed without re-encoding? | Yes. Four bytes changed in a copy, and other software read the new time. | Lossless timecode repair (8.3) |
| Can we write timecode, including drop-frame? | Yes, at 25 and 29.97 frames/s | Written in every export |
| Does the preview get the right frame? | Yes. No wrong or missing frames in 640×360 and in 3840×2160 at 60 frames/s, also across two joined clips. Exact jumps took 7 to 29 ms. | Values can match the shown frame exactly. Later trials showed that this needs more than the player's own times (14). |
| Does a second transparent video track show in an ordinary player? | **No.** Apple's player view, which Mac apps use to play video, showed only the first track. Editing programs were not tried. | "Separate" means a separate file by default (15.2) |
| Does merging two GPS receivers help? | Yes in simulation, with the right method. A plain average did not help. | Method chosen from the result (10.3) |
| Do the chosen Swift features work? | Yes, with strict checking and all warnings as errors | Rule 2 is realistic |
| Can Apple's tools check our documentation? | Partly. Private items, missing parameter sections and inline comments go unnoticed. | We add a small checking tool (22.3) |
| Does shared code build for iPhone on this Mac? | Yes | Rule 14 can be checked from day one |
| Can Metal code be compiled? | Yes, after Xcode's Metal Toolchain was installed. It is a separate download of 839 MB. | It is listed in [CONTRIBUTING.md](CONTRIBUTING.md#get-the-code) |
| Can Metal code be tested from the command line? | Yes. It compiles in `swift test`, runs on the graphics processor, and a wrong shader makes the test fail. | One command tests all shared code (22.3) |
| Can the shared code and the Xcode project lie in the same folder? | Yes | The structure in section 4 works as drawn |
| Does the sandbox work when the app is built without a developer account? | Yes. The app could not write outside of it, and macOS showed no warnings. | Anyone can build and try the app |
| Can SwiftUI's own documents, new in macOS 27, hold the projects? (tried on 25 December) | **No.** They can freeze the app: always when a project is duplicated, and when it is changed and saved at the same moment. | On the Mac, projects are documents of AppKit (17) |

**Encoding speed** for 3840×2160 at 29.97 frames/s, 300 frames, one run each, simple artificial picture:

| Format | Normal setting | Speed-first setting | Size of 10 s, normal setting |
|---|---|---|---|
| ProRes 4444, transparent | 200 frames/s | — | 180 MB |
| HEVC, transparent | 21 frames/s | 34 frames/s | 4 MB |
| HEVC | 41 frames/s | 66 frames/s | 3 MB |
| H.264 | 40 frames/s | — | 3 MB |

Real video gives larger files. ProRes 4444 is six to ten times faster than transparent HEVC, so it is the standard choice for transparent export.

---

## 4. Structure

```
QuickOverlay/
├── README.md  CONTRIBUTING.md  LICENSE  Notices.md
├── Inspiration.md  Implementation.md  Todo.md
├── .github/                 forms for issues and pull requests; the rules are in CONTRIBUTING.md
├── Package.swift            all shared code
├── QuickOverlay.xcodeproj   the Mac app
├── Strict.xcconfig          warnings in Metal code become errors when we check
├── App/                     start-up, menus, Mac-only parts
├── Sources/                 one folder for each module below
└── Tests/                   one test folder for each module, speed tests, and shared helpers
```

| Module | Job | May use |
|---|---|---|
| `OverlayFoundation` | Time, units, positions, statistics | — |
| `MovieContainer` | Reads the structure of MP4 and MOV files and changes timecode in copies | `OverlayFoundation` |
| `Telemetry` | Telemetry model, readers and writers for every format | The two above |
| `TelemetryAnalysis` | Cleaning, calculated values, matching in time, laps, merging | `Telemetry` and below |
| `Cartography` | Map data, projections, terrain | `OverlayFoundation` |
| `OverlayModel` | Project, items, placement, templates, and what each item wants drawn | `TelemetryAnalysis` and below |
| `OverlayRendering` | Turns that into pixels with Metal | `OverlayModel`, `Cartography` and below |
| `MediaPipeline` | Playback and export | All above |
| `OverlayInterface` | SwiftUI views shared by Mac, iPhone and iPad | All above |
| `ProjectChecks` | Tool that checks our own rules. Not part of the app. | — |

Dependencies only point downwards. The checks in section 22.3 stop the build if a module uses one that it may not use. Modules below `OverlayRendering` never touch Metal, and modules below `OverlayInterface` never touch SwiftUI, so they can be tested without a window.

---

## 5. Main objects

| Object | Kind | Job |
|---|---|---|
| `ProjectDocument` | Class on the main actor, only on the Mac | A project that is open, with its window and its file |
| `MenuBar` | Value, only on the Mac | All commands of the app, with their keys |
| `PlaybackMenu` | Class, only on the Mac | The commands for playing. Knows when a key belongs to a text or to another window, and takes care of keys that are held down |
| `ProjectWorkspace` | Observable class on the main actor | Everything that belongs to one window: the project, its open videos, and what the user is choosing |
| `ClipSelection` | Value on the main actor | Some recordings of a project, and what can be done with them: move, join, split and remove |
| `ProjectPreview`, `OpenClip` | Observable class and value on the main actor | Open the recording that is seen in the window. The one before stays until the new one has something to show |
| `TelemetryReading`, `TelemetrySign` | Observable class on the main actor, and a view | Read everything that items can show, and show how far that is |
| `ShownItems` | Class on the main actor | Keeps the overlay as the project and the telemetry are, and prepares it beside the main thread |
| `ItemPainter`, `ItemPicture` | Actor and view | Draw the small pictures in the library |
| `Playback` | Observable class on the main actor | What the menu bar, the keys and the buttons do with this recording, so that all of them agree |
| `OverlayProject` | Observable class on the main actor | What the user works on: clips, sources, items and settings, with undo |
| `ProjectSnapshot` | Immutable value | A frozen copy of the project for saving, preview and export |
| `ProjectClip`, `MediaReference` | Values | One recording in the project, and one of the files that it consists of: where it is, and how to recognise it |
| `ProjectMedia` | Observable class on the main actor | Opens the videos of a project in the background, keeps them open, and tells how far it is. Finds out which ones are gone together with a disk |
| `MediaError`, `RejectedFile` | Values | Why a video is not used although its file is fine, and which file it is |
| `ProjectFile`, `ProjectFileError` | Values | A project in the form in which it is saved, and why one cannot be opened |
| `MovieFile` | Immutable value | One open video file: its parts, its tracks, and what is wrong with it |
| `MovieTrack`, `MovieSample` | Values | One track, such as pictures or telemetry, and one piece of it: where it is in the file, and when it is valid |
| `TrackSegment` | Value | A part of a track, and when it is shown in the video |
| `PictureFormat`, `FrameRate` | Values | The size that a video has on the screen, and exactly how many pictures it has in a second |
| `PictureFraming` | Value | Which part of a stored picture is shown, and which way up |
| `PictureTimes` | Value | When each picture of a recording is seen, also if they do not last equally long |
| `MovieDetails` | Value | When, where and with which camera a video was recorded, as far as its file tells |
| `MovieIdentity` | Value | Tells a video from all others, wherever its file is and whatever its name is |
| `Box`, `OuterBox` | Values | One block of a video file: held in memory, or only its place in the file |
| `GoProCollector` | Protocol | Understands one kind of GoPro stream, and turns it into measurements |
| `GoProRecording`, `GoProStream` | Values | Every sensor in a video from a GoPro. Values are read only when they are needed. |
| `MeasurementKind`, `MeasurementValues` | Values | What was measured, no matter by which device, and all of its readings |
| `TelemetryReader` | Protocol | Recognises one format and turns it into a source. One type for each format. |
| `TelemetrySource` | Immutable value | Everything recorded by one device, with its measurements |
| `TimePoint` | Generic value | A moment on one timeline, in whole nanoseconds |
| `StatedTime` | Value | A date as a file states it: with its time zone, or with the doubt about it |
| `Quantity`, `MeasurementUnit` | Values | What can be measured, the units it can be shown in, and exact conversion |
| `ValueFormatter` | Value | Writes a value as text in one unit, in the way of the user's region |
| `Coordinate` | Value | A place on Earth. Impossible places cannot be created. |
| `Geodesic` | Value | The shortest way between two places: its distance and direction |
| `Direction`, `Orientation` | Values | A direction on a map, and how a camera is turned in space |
| `SampleTimes` | Value | The times of all readings from one sensor; finds the reading for any time |
| `SampleSeries` | Generic value | Times and values of one measurement; finds the value at any time |
| `Interpolatable` | Protocol | A kind of value that can be calculated between two readings |
| `Envelope` | Value | The lowest and highest value in any period, for charts and the timeline |
| `Distribution` | Value | What is normal among many values: median, quantiles and spread, not disturbed by faults |
| `ExplainedError`, `ErrorExplanation` | Protocol and value | An error that says what happened, why, and what can be done |
| `ReadableFile`, `DiskFile` | Protocol and class | A file of which any part can be read, and the one on a real disk |
| `ByteView` | Value | A part of a file in memory. Numbers can only be read through it, and it checks every place and length. |
| `FourCharacterCode` | Value | A name of four characters, which camera files use for everything they hold |
| `FileSearch` | Value | Finds the videos in the folders that the user has chosen |
| `FileAccess` | Class | Keeps the right to read what the user has chosen, as long as it is needed |
| `FileBookmark` | Value | Finds a file again after the app was closed, even if it was moved or renamed |
| `OpenFileLimit` | Functions | Lets the app have thousands of files open |
| `Disk` | Value | Tells on which disk a file is, and if the app still has a file open there |
| `EjectionWatcher` | Class on the main actor | Lets the app close its files before macOS ejects a disk |
| `AwakeDisplay` | Class | Keeps the display from going dark while a video is played |
| `WebClient`, `HTTPSClient` | Protocol and value | The only way to the internet, and the one with real connections |
| `WallClock`, `SystemClock` | Protocol and value | The date and time of day, and the one that the Mac shows |
| `RecordedVideo` | Immutable value | An open video together with its telemetry |
| `RecordedTelemetry` | Actor | The telemetry of one video. Reads it once, when somebody needs it, and stops if nobody waits any more |
| `PictureStorage` | Value | Where the pictures of each moment are on the disk, in large pieces |
| `ReadAhead` | Class on the main actor | Reads the next pictures before a fast player needs them |
| `DiskCourtesy` | Class | Lets a player use the disk first, while telemetry is read |
| `VideoLoader` | Value | Opens many videos at the same time, with progress, and hands over each one as soon as it is ready |
| `Chapter` | Value | What is known about one file, to find the file that goes on where it ends |
| `JoinedVideo` | Immutable value | A whole recording, in however many files it is: one timeline, and everything that was measured |
| `TelemetryLibrary` | Actor | Loads sources and keeps them in memory |
| `ClockMapping` | Value | Converts between a source's time and the video's time |
| `OverlayItem` | Value | One item in a project: what it shows, its style, its place and its settings. It is stored with the project |
| `ItemPlace` | Value | Where an item is, measured from the nearest edge or from the middle |
| `ItemOverlay` | Value | All items of a project on one recording. Only new items are prepared again when something changes |
| `ItemCatalog` | Value | Everything that can be put on a video, sorted into classes; fills the library |
| `ItemClass` | Enumeration | The 17 classes |
| `ItemMeasure` | Enumeration | What an item shows, where the values come from, and how far its scale reaches |
| `ItemTemplate`, `GaugeStyle` | Value and enumeration | A measurement in one style, as it is offered in the library, and the styles |
| `RouteSummary` | Value | What the satellites tell about a whole recording in a few numbers: quality, times, distance and speeds |
| `CrediblePeak` | Value | The highest speed that a receiver has probably really reached. Decides how far the scale of a dial reaches |
| `Gauge` | Protocol | One style. It fills the space that it gets, and can show any measurement. |
| `GaugeOverlay` | Value | A gauge on a video, with its place and everything that was measured |
| `DigitGauge`, `DialGauge`, `BarGauge` | Values | The first three styles |
| `GaugeSubject`, `GaugeScale`, `GaugeLook` | Values | What a gauge shows, the range of its scale, and its colours |
| `GaugeReading` | Value | What a gauge shows at one moment: a number as text, and a place on the scale |
| `DisplayList` | Value | The shapes, text, pictures and maps for one frame |
| `DisplayElement`, `DisplayGroup` | Values | One thing in the list, and several that are placed, cut off and faded together |
| `Overlay` | Protocol | Everything that is drawn onto a video. It returns the list for any moment, on any thread. |
| `Outline` | Immutable object | The edge of a letter or of any other shape |
| `Typesetter`, `TextLine` | Class and value | Turns a text into letters, and the line that comes out of it |
| `TextArranger` | Value | Lets Core Text choose the letters of a text and place them |
| `EmojiPainter` | Value | Makes pictures of emoji, because they have no outlines |
| `DigitSet` | Value | The ten digits of a script, all with the same width |
| `LetterJoiner` | Value | Makes one shape of letters that are connected, as in Arabic and Hindi |
| `RecentValues` | Generic value | Keeps what took time to prepare, such as letters, as long as it is used |
| `GraphicsProcessor` | Value | The part of the Mac that draws, with all programs that run on it |
| `FrameRenderer` | Actor | Turns display lists into pictures, several at the same time |
| `ScreenRenderer` | Class for one thread | Draws onto the screen. It leaves out a picture rather than being late. |
| `DrawingPlan` | Value | A display list in pixels, without what nobody would see, as a few steps for the graphics processor |
| `ShapePlacer` | Value | Turns a simple shape into the few numbers that the graphics processor needs |
| `OutlineCells`, `OutlineStore` | Values | An outline cut into small cells, and the memory that keeps those that were used last |
| `ImageLevels`, `ImageStore` | Values | The sizes in which an image is kept, and the memory that keeps those that were used last |
| `PictureSize`, `DrawnPicture` | Values | How many pixels a picture has, and a finished picture that the app itself looks at |
| `VideoPicture` | Value | One picture of a video, in the memory of the decoder. The graphics processor reads it there. |
| `SurfaceStore` | Value | Keeps the memory of the decoder ready for the graphics processor, as long as pictures follow each other |
| `VideoColors`, `ColorPrimaries` | Values | What the numbers of a video mean, and which red, green and blue it uses |
| `TileStore` | Actor | Map tiles from memory, disk or network |
| `PlayableRecording` | Value | A recording in the form that Apple's player needs: all of its files in one sequence |
| `PreviewPlayer` | Observable class on the main actor, one for each opened recording | Plays it at any speed, stops exactly at the picture that is seen, and jumps to exactly the right one |
| `DiskInquiry` | Class on the main actor | Asks the disk for pictures that stay away, because Apple's player does not say why |
| `PictureReceiver` | Class, created by AVFoundation | Receives every picture that macOS has decoded, and keeps it until it is due |
| `PictureRecognition` | Value | Finds out which picture macOS has handed over, and refuses old ones, above all after a stop |
| `PictureQueue` | Value | The pictures that wait, each with the moment at which it is due |
| `PicturePace`, `ScreenRhythm` | Values | Tell how late a picture may still be seen, and how often the screen shows another one |
| `PlayerPictures`, `ShownPicture` | Class for any thread, value | Hand out the picture for a moment to the drawing, with its number and its exact time |
| `PlaybackError` | Value | Why macOS cannot play a recording |
| `PreviewScreen` | Observable class on the main actor, one for each opened recording | Shows a recording and its overlay. The interface only says what is drawn, and how large. |
| `ScreenThread`, `ScreenPainter` | Classes | The thread that draws, and what it does each time the screen can show something new |
| `ScreenMailbox`, `Bell` | Classes for any thread | Hand the newest wishes to the drawing thread, and wake it |
| `ExportSession` | Actor | One export from start to finish |
| `ExportQueue` | Observable class on the main actor | Waiting, running and finished exports |

**What "object-oriented" means here**

- Things that have identity and change over time are classes or actors.
- Data that travels between threads is an immutable value.
- Variants share a protocol, not a deep family tree. A new gauge or file format is a new type; existing types stay unchanged.
- Objects receive what they depend on when they are created. There are no global shared objects, so tests can supply their own clock, files and network. `ProjectChecks` stops code that goes around these protocols. Writing files gets its protocol in phase 6, where the first code needs it.

**One principle carries the whole design: the picture at a given time depends only on the project and that time.** No item remembers the previous frame. This makes jumping around exact, preview and export identical, and interrupted exports safe to continue. Smooth movements, such as a map camera, are therefore calculated for the whole recording in advance.

---

## 6. Telemetry model

- **Time** is stored as whole nanoseconds. The exact time of a frame can always be found again from them, and exports keep the video's own fractions.
- **Values** are stored in standard units (metres, metres per second, radians, kelvin and so on), except latitude and longitude, which stay in degrees. They are converted only for display and for files. The app has its own exact factors, because those in Apple's units are rounded.
- **Each measurement** states what it is, its unit, its measured rate, and whether it was recorded, calculated or merged.
- **Each source** also keeps the camera model, settings, highlight marks and all fields it did not understand.
- **Between two readings** the value is calculated according to its kind: along a line for speed, the shortest way round for directions, properly for orientations, and unchanged for gears and settings.
- **Gaps are not filled.** If the time between two readings is more than five times as long as nine of ten intervals in the recording, the value is "missing". This suits both even sensors and watches that record irregularly. Five is a starting value until it is tested with real recordings. Each item decides how to show that a value is missing.
- **Long recordings** also store lowest and highest values for coarser steps, so charts and the timeline draw quickly even with millions of readings.

---

## 7. Reading files

### 7.1 Video structure

`MovieContainer` reads the box structure defined for MPEG-4 and QuickTime files: tracks, sample tables, timing, edit lists, timecode, user data and file-level metadata. It supports files larger than 4 GB, both ways of storing offsets, and fragmented files.

It reads only the parts it needs from chosen places in the file, up to eight at the same time. Measured on the internal disk, that is four to six times faster than one after the other. The file is not mapped into memory, because pulling out a memory card would then crash the app. Tried with a disk that was removed by force while a file was open: the app gets an ordinary error.

Opening a video needs only a few short reads, however long it is, because every part tells where the next one starts. Then the index is read, which is about 100 megabytes for a whole day of video. Measured with real recordings:

| Recording | Time to open |
|---|---|
| More than 200 GB, from an external SSD | 18 ms, and 5 ms if it was opened shortly before |
| One chapter of 4 GB, from a network drive | About 70 ms |
| The same, eight files at once | About 30 ms for each file |
| 24 recordings with all of their sensors, four at once, from an external SSD | 1.5 s, and the first one is ready after 0.08 s |

**Places and times are exact.** They were compared with what macOS finds in 31 real recordings: more than ten million pictures and pieces of sound, all of them the same, in about a tenth of the time. macOS does not show the telemetry of a GoPro, so those 186,752 pieces were checked by their content. Each one starts and ends as GoPro describes it.

**Recordings that were interrupted are complete up to the crash.** Phones and some cameras write a video in fragments, each with its own description. The app reads them after the index, by the same rules as Apple's player, so telemetry stays beside the pictures that are shown. The rules were found with more than 100 artificial files:

- Pictures follow each other, also if a fragment says that it starts at another time.
- Fragments are numbered. The first one that is missing or damaged ends the recording.
- If pictures are stored in another order than they are shown, macOS can leave out the last one. The app counts it. This is the only difference.

Every fragment has to be visited. An artificial recording of four hours with one for each second opens in 4 s from the internal disk, and in 0.1 s if it was opened shortly before. From a network drive it would take minutes.

**Cut videos keep their telemetry in step.** Some programs cut a video without encoding it again. They only add an edit list, which says what to show and when. The app follows it exactly as Apple's player does, which was tried with 16 different lists. There are two differences, both on purpose: a list without entries is ignored, because it says nothing, and the start-up delay of AAC sound, which macOS skips by itself, is left to macOS.

**Size and shape are those on the screen.** Phones store upright videos lying on their side, some cameras store narrow pictures that are shown wider, and some pictures have edges that nobody shall see. A file can state the size in four places, and they can contradict each other. So we tried with 75 videos what Apple's player does:

- Only the description of the format decides about size and shape. It holds the size of the stored pictures, the part that shall be seen, and the shape of a pixel. The shape can also be hidden in the encoded video, and the player uses it then too. macOS reads the description for us, so the result is always the same. It takes 5 µs, and 200,000 damaged descriptions did no harm.
- The header of the track only decides which way up the pictures are. The player knows quarter turns and mirrors, and only if they are exact. It ignores every other angle, and the size that is stated there.
- The player does not show a video without a size, so the app does not either.

All 40 real recordings that we compared have the same size as in the player.

**The frame rate is exact,** such as 60000/1001, if at least nine of ten pictures last equally long. Otherwise it is the average. In 189 real recordings, frame rate and date were the same as in macOS.

**Every picture has its own time.** The pictures of a phone do not last equally long, a busy camera leaves some out, and a cut can go through the middle of one. So the app never calculates with the frame rate. It has a list of when each picture is seen, over all files of a recording. The rules are those of Apple's player, found with about 30 videos whose pictures carry numbers:

- A picture stays until the next one appears, also if the video shows nothing for a while. The first one is seen from the start.
- A picture that a cut goes through is seen from there on. If it is on both sides of the cut, it counts once.
- A picture that would only appear after the stated end of the track is never seen.

In 40 real recordings with 12.9 million pictures, all times are the same as in macOS. One of them shows why the list matters: a single picture lasts 38.7 ms instead of 20. With 50 pictures a second, everything after it would be off by almost a whole picture. For a recording of almost six hours, with more than a million pictures, the list is ready after 15 ms, and one search takes 40 ns.

**Date, camera and place are hints.** Makers write them in several ways, and the app reads the common ones: those of Apple, Android and GoPro. A date comes from the clock of the camera, which is often wrong. Many cameras do not tell the time zone, so the app keeps this doubt and shows it. A GoPro writes the start of the whole recording into every chapter, and other devices write the end. Latitude and longitude of exactly zero are ignored, because cameras write them when they do not know where they are.

AVFoundation is still used for what it does well: decoding, playing and encoding.

### 7.2 GoPro

- Complete reading of GPMF: every value type, nested structures, custom structures and compressed streams.
- All sensors are found first, and values are read only when they are needed. Measured with a recording of 5.8 hours on an external SSD: 1.3 s to find 15 sensors, and as long again to read all of their 43 million values.
- Compressed streams are read as GoPro's own program writes them. GoPro's reader shows changes a few readings too early. This was found with 1,188 recordings from their writer, and 280 depth pictures from a real camera fit only our way.
- Scale factors, units, axis order and time stamps that apply to later samples are handled as GoPro describes them.
- The axes of motion sensors are the same for every model: up, right and forward, as seen from behind the camera. GoPro itself counts left and back as positive, so the app turns these two around. The Fusion and the first programs of the HERO6 name a wrong order in their files; there, a table from GoPro is used. All directions were compared with the pictures of the sample videos: a HERO6 that looks down at a table, a Fusion that leans to its left. The scaled values are equal to those of GoPro's own reader or, where it refuses a stream, to those of a separate test program.
- The rate of every stream is measured from its total sample count. It is never assumed.
- Each reading gets its own time. Newer cameras write when they made the first reading of each second. The app compares that clock with the exposure times, which belong to the pictures. This moves slow sensors, such as GPS, by up to 0.1 s compared with the start of the second. In three recordings of up to 5.8 hours, all of these times were kept to a tenth of a millisecond, also after interruptions.
- Older cameras write only how many readings there are. There, a line through about 30 seconds gives the time and the rate. Lists that depend on the picture, such as faces, are not forced into a steady rate.
- Both `GPS5` and `GPS9` are read. If a file has both, `GPS9` is used, because each point has its own time and quality.
- Places, speeds and dates count as missing while the receiver has no fix. Cameras repeat their last known place then. In one real recording this lasted for 3,532 of 3,560 seconds. The height also counts as missing if it was only assumed (2D fix).
- Newer cameras state that heights are above sea level. Older ones give the height above the ellipsoid, which can be 100 m different. The app keeps the two apart.
- The time in `GPS5` streams is only a rough guide. In HERO8, HERO9 and MAX recordings, it jumped by about 1.2 s after the first second, and in a HERO11 it was 1.4 s later than that of `GPS9`. Matching by clock (8) therefore compares the whole recording, never one reading.
- The directions were also confirmed with seven real HERO9 recordings and about 21,000 seconds of movement. When the satellites say that the speed grows, the sensor feels a push from behind. In a right turn, it feels one to the right, and the rotation around the axis that points up is negative. In a complete HERO9 recording of an hour, all 7,250,026 values were equal to those of GoPro's own reader.
- Orientation and gravity use the same axes as the motion sensors. GoPro does not describe theirs, so they were found by comparison: in recordings from a HERO8, a HERO9 and a MAX, the orientation turns as the rotation sensor says, and gravity then points to the sky.
- Faces, scenes and colours are kept as one list for each picture, also if it is empty, so that a face disappears when the person leaves. All four known forms of faces are read. Only the one from the HERO6 could be checked with real faces.
- Values that cannot be true are left out. Real cameras write some: a HERO8 an average sound louder than its peak, and a MAX huge numbers for the evenness of the picture.
- Compasses (`MAGN`, `MNOR`) stay unknown streams for now, because the direction of their axes is not described. A compass that points the wrong way would be worse than none.
- Unknown streams are kept with their numbers, texts, units, times and rate, and can be used through the "Custom" class. Unknown settings are kept too, under the names that GoPro gave them.
- Telemetry that another program copied out of a video can be opened like the video. Such a file has no times. The app then uses the camera's clock, which gives the same times as the video, or for the HERO5 to HERO7 the number of pictures in each piece: together with the known speed of the motion sensor, it tells whether the video had 24, 25 or 30 pictures a second (or a multiple). Tested with ten sample videos and a real recording of an hour, whose telemetry was opened both ways: all values were equal, and the times differed by at most 5 ms (38 ms for a Fusion).
- No file is trusted. Boxes, pieces, readings and unpacked values are limited, so that a small damaged file cannot fill the memory. The tests open thousands of damaged files. Longer runs with 800,000 damaged recordings and 400,000 damaged videos passed; the slowest recording took 27 ms, and 14 MB of memory were used. The first run found one crash, a packed value with a wrong size, which is corrected.
- An entry with a damaged name is left out and reported. If the next entry follows where it should, everything after it is still read.
- Settings and highlight marks come from the file header. The app tells marks that were made by hand from those of the camera itself. The known serial numbers and other identifiers are left out, so nobody publishes them by mistake. One number that stands for the camera is compared, to keep the files of two cameras apart (8.4), but never shown or saved. No recording with marks in a second chapter was found, so it is not known if their time starts again in each chapter.

### 7.3 DJI

- Subtitle telemetry in all forms listed in [Inspiration.md, 7.2](Inspiration.md#72-dji), from separate files and from inside the video.
- The binary `djmd` track (phase 14). Its field numbers differ by model, so each model has its own table and needs a real file as proof.

### 7.4 Other cameras

Phase 14, in this order: CAMM, Insta360, phones, Sony and Canon, dashcams, Autel. **A camera is called supported only when a real file from it has been read correctly.** Until then it is marked "not confirmed" in the app and in the documentation.

### 7.5 Separate data files

| Format | Read | Write | Notes |
|---|---|---|---|
| GPX 1.0 and 1.1 | 7 | 7 | With heart rate, cadence, power and temperature extensions |
| TCX | 7 | 7 | |
| KML and KMZ | 7 | 7 | Timed tracks. Lines without time can be used as a route only. |
| GeoJSON | 7 | 7 | |
| CSV and TSV | 7 | 7 | Columns and units recognised, and correctable by hand |
| NMEA 0183 | 7 | — | |
| IGC, VBO | 7 | — | |
| DJI `.SRT` | 7 | — | |
| Subtitles with live values | — | 7 | For viewers who want to switch the values on and off |
| UDDF, Subsurface | 14 | — | Dive logs |
| FIT | 7 | — | Our own reader, made in a clean room ([23.3](#233-the-fit-format)) |

The numbers are phases. The type of a file is decided by its content, not by its name.

**Files from Bosch eBike Connect**, the older of Bosch's bike apps. This was found out with 424 real files. The oldest and the newest are four years apart and have the same form.

| File | Holds |
|---|---|
| GPX | Position, height and time, once a second. Nothing about speed, cadence or power. |
| TCX | The same points. Each one also has the distance and speed of the wheel, the cadence, and the power of the rider. 2 to 3% of the points have no position. Half of these are at the start, before the phone has found its satellites. The others are gaps of a few seconds. |
| CSV | Only a summary, with one line for each ride |

These facts matter for the readers:

- **A trip is several rides in one file.** They are written as one track, so there can be hours between two points. The CSV file tells when each ride begins.
- **The same ride can be in two files**, by itself and as a part of a trip. All values are then equal. It must never count as two sources that confirm each other ([section 10](#10-several-sources)).
- **Nothing is written while the bike stands still**, or moves slower than 3 km/h. The positions before and after such a pause are less than 25 m apart in 95% of all cases. This is a stop with a speed of zero, and not missing data.
- **Speed and distance do not fit together.** In the typical ride, the distance is within 1% of what GPS says, but the speed is 6% too high. Matching by speed must therefore compare how it changes, not how high it is.
- **GPS follows the wheel** in the same second, or one second later, in most rides.
- **The times in the CSV file are UTC**, although it does not say so.
- **A heart rate of 0** in the summaries means that none was measured.
- **The name of the rider** is in the GPX file, and the serial number of the bike's display is in the CSV file. Neither is ever shown or exported.
- **The names can end in `.tcx-2`** if there were several rides in a day.

**Files from Strava.** This was found out with 104 real activities, both walks and rides on an electric bike. Strava offers two files for each of them: the original, which is FIT or TCX, and a GPX file that Strava makes from it. The FIT files have not been read yet, because that has rules of its own ([23.3](#233-the-fit-format)).

- **The GPX file holds** position, height and time, once a second. Some also have heart rate, cadence and power, but none has speed or distance. The power is in a field that neither GPX nor any of the known extensions defines.
- **Standing still is written in two ways.** Either there is nothing for a while, or the same position is repeated, once for almost ten minutes. After such a gap on a bike, the next position is less than 22 m away in 95% of all cases.
- **A repeated position can also be a missing one.** In rides that come from Bosch's app, Strava replaces every missing position with the last known one. The next real position tells which it was. If it is far away, the bike was moving, and the repeated ones count as missing.
- **Positions jump.** In a typical walk, the largest speed from one second to the next is 67 km/h, and in the worst one 650 km/h. They must be cleaned (9.2) before speed is calculated from them.
- **A heart rate can be wrong.** A few readings are below 30, and one is 11.
- **A ride from another app is a copy.** It has the same times, and most positions differ by about 3 cm. Single ones differ by up to 7 m. Such a copy must never count as a second source either.
- **The names can end in `.fit-2`** if there are several activities with the same title.

### 7.6 Damaged and hostile files

A file from the internet can be damaged or made to cause harm. Every reader therefore checks each length before using it, limits nesting and memory use, ignores external references in XML, and stops when cancelled. The result is either the usable part of the data with a clear note, or an understandable message. It is never a crash.

- Readers get their bytes only through `ByteView`, which cannot give anything from outside of its part. The checks are therefore in one place, and are tested there.
- A video whose copying stopped can be opened if its index is there. The app then says that the end is missing.
- An index of more than 1 GB, or a file with more than 500,000 parts, is not believed. A day of video needs less.
- A file without an index is still being written, or its camera lost power. The message explains both.

---

## 8. Time and timecode

### 8.1 Four kinds of time

| Time | Meaning |
|---|---|
| Video time | Seconds from the start of the video in the project |
| Track time | Seconds from the start of one track inside a video file. The edit list of the file connects it to video time. |
| Source time | Seconds from the start of one telemetry source |
| Clock time | Real date and time in UTC |

Each has its own type, so the compiler stops code that confuses them.

A `ClockMapping` connects source time to video time with a shift and a speed. The speed handles clocks that drift and videos recorded in another tempo. Several matched moments can be used when the tempo changes.

### 8.2 Matching a source to the video

Data stored in the video is already matched. A separate file is matched like this:

1. **By clock.** GPS time is compared with the video's GPS time, or with its date if there is no GPS. If the times do not overlap, all time zone offsets are tried. For a later chapter of a GoPro recording, the length of the chapters before it is added to its date (7.1). This gives a first answer.
2. **By signal.** The same quantity in both sources is compared at every possible shift: speed first, then turning, altitude or G-force. Two cameras can also be compared by motion sensors and sound. This refines and confirms the first answer.
3. **By hand.** Drag the curve, match a moment, line up start or end, or move one frame at a time. Two matched moments also correct the speed.

Every automatic result shows its method and its confidence. If two shifts fit almost equally well, the app says so and asks. It does not choose silently.

### 8.3 Timecode

"Adjust or recreate timecode" is understood as two things, and both are covered: matching the telemetry to the video (8.2), and changing the timecode stored in the video.

- **Read** existing timecode, including drop-frame, for all common rates from 23.976 to 240 frames per second.
- **Create** it from a typed value, GPS time, the file's date, or another clip.
- **Shift** it by time or frames, or continue it across chapter files.
- **Save** it in three ways:
  1. Change only the start value in a copy. The video itself stays untouched.
  2. Add a timecode track to a copy that has none, still without re-encoding.
  3. Write it into an export.

If the original and the copy are on the same APFS disk, the copy is made instantly and takes almost no extra space.

### 8.4 Chapters, time-lapse and slow motion

- A GoPro starts a new file when the old one is full. The HERO9 does it after 4 GB, which is 5 minutes and 20 seconds in 4K. The app joins these files when they are added to a project, also if a part is added later.
- **Everything that is known about two files must fit.** They must come from the same model and the same camera, and have pictures of the same size. The date must fit too: a GoPro writes the start of the recording into all of its files. Then the names decide, such as `GX010141` and `GX020141`, or `GOPR0141` and `GP010141` for older models.
- **Renamed files are recognised by the count of the camera.** It numbers every picture, and goes on in the next file. This was true at all 116 places where 13 real recordings continue in another file.
- **In doubt, nothing is joined.** This is so if two files fit equally well, or if a part in the middle is missing. What the user has divided is never joined again by the app. The user can always join and split by hand.
- **Measurements go on without a gap.** Cameras store some readings a little too early or too late, so that they are in the wrong file. The app gives each one its right time. Six real recordings were divided into three or four parts and read as one again: no reading was missing or doubled. The times differed by at most 0.06 ms for sensors with a clock, and by 4 ms for the satellite receiver.
- If a video was cut, the values change exactly when the pictures do, and nothing is shown that was cut away.
- This was tried with recordings that had been joined, not yet with separate files straight from a camera. Models other than the HERO8 and HERO9 are not confirmed.
- For time-lapse, TimeWarp and slow motion, the camera's stated tempo is the starting point, and GPS time is used to check it.

---

## 9. Cleaning and calculated values

Limits in this section are starting values. Tests with real recordings decide the final ones.

### 9.1 GPS quality

Each GPS point gets an expected error in metres:

1. From the accuracy the device reports, if it does.
2. Otherwise from its DOP (how well the satellites are spread) multiplied by a typical range error.
3. Otherwise from how much the points jump around compared with their neighbours.

The summary shows the share of points with a fix, DOP and expected error, and a grade:

| Grade | DOP |
|---|---|
| Excellent | below 2 |
| Good | 2 to 5. GoPro calls values below 5 good. |
| Usable | 5 to 10 |
| Poor | above 10, or no fix |

### 9.2 Cleaning

- Points without a fix, with impossible speed, or outside a chosen area are left out.
- Smoothing looks both backwards and forwards, so the result is not delayed.
- Original data is always kept. Cleaning can be adjusted or switched off at any time.
- GoPro cameras before HERO8 store altitude above a mathematical ellipsoid, not above the sea. It is corrected with a geoid model, once the licence of a suitable grid is confirmed.

### 9.3 Calculated values

| Value | Method |
|---|---|
| Distance | Sum of the steps between accepted points on the WGS 84 ellipsoid. A step counts if it is at least 3 m long, so standing still adds nothing. If the measured speed cannot explain it, the receiver has made a mistake, and the speed counts instead. |
| Speed | Measured speed if there is one, otherwise from positions over a short time |
| Course | Direction of movement. Held when almost standing still. |
| Slope | Height difference over at least 20 metres of distance |
| Gain and loss | Height changes that exceed the noise |
| G-force forwards and sideways | Change in speed, and speed multiplied by rate of turn |
| Lean angle on two wheels | From speed and rate of turn, assuming a balanced turn. Shown as "calculated". |
| Averages, highest, moving time | From cleaned values |
| Zones | From the user's own limits |

**Distance, speed and height were compared with the truth.** Nine recordings of a HERO9 belong to rides of an eBike that has a sensor at its wheel. Both know the time of the satellites.

| Method | Compared with the wheel |
|---|---|
| All steps between two positions | 3 % too short to 35 % too long |
| The measured speed, added up | 5 to 15 % too short |
| **Steps of 3 m that the speed can explain** | **2.1 % wrong on average, 4.1 % at worst** |
| Height gain, without smoothing | 2 to 11 times too large |
| Height gain, smoothed over two minutes | Right to 3 times too large |

- **The height gain is not shown yet.** A wrong number would be worse than none. Phase 9 needs a better method, or another source for the height.
- **The speed of a HERO9 seems to be about 5 % too low.** The positions agree with the wheel, but the speed does not. Phase 9 has to find out why, and whether it can be corrected.

### 9.4 Laps

A finish line is found where the route first crosses itself in the same direction, or it is placed by hand. Crossing times are calculated between GPS points. Sectors, best lap and live time difference follow from this.

### 9.5 Privacy zones

The user can hide chosen places, and the start and end of a route within a radius. Hidden parts are removed before anything is drawn or exported, so no item can show them by mistake. This covers maps, coordinates, charts and exported data files. If a video file with its telemetry is copied, the app warns that the copy still contains every position.

---

## 10. Several sources

### 10.1 Separately

Every item chooses its own source. New items use the project's main source.

Several videos in one project can belong together or not. They may be parts of one ride, several cameras on the same ride, or different rides. So the user decides if their telemetry is combined or stays separate, and the app never assumes it ([D13](#28-decisions)).

### 10.2 Together

An item can show several sources at once: dots and routes in different colours on one map, several lines in one chart, or two values side by side. The distance and the time gap between two sources are available as measurements.

### 10.3 Merged into one

| Choice | What happens |
|---|---|
| **Prefer** | For each measurement, one source is used and the others are ignored |
| **Fill gaps** | The best source is used, and the others only where it has nothing |
| **Merge** | Positions are combined statistically, weighted by quality |

Merging works in six steps:

1. Match all sources in time (8.2).
2. Compare the routes. If they are further apart than their errors can explain, warn that they are probably different trips and suggest showing them separately.
3. Give every point an expected error (9.1).
4. Run a Kalman filter forwards and backwards through the recording. It estimates position, speed and acceleration, and **for each receiver a slowly changing error of its own**. GPS errors drift over minutes, and a method that ignores this trusts bad data too much.
5. Leave out points that do not fit what the filter expects.
6. Store the result as a new source with an expected error for every point. The user can see which receiver contributed where.

Heart rate and similar values are not averaged by default. The best source is used, and gaps are filled from the next.

### 10.4 Why this method

The methods were compared on 48 simulated rides of ten minutes with two receivers, a camera and a watch. Each had a period of poor signal, the watch also lost its signal for 30 seconds, and only the camera measured speed directly. The error is the root mean square distance to the true position in each ride, averaged over all rides.

| Method | Error | Better than both receivers alone |
|---|---|---|
| The better receiver alone (camera) | 5.8 m | — |
| Plain average | 5.6 m | 26 of 48 rides |
| Average weighted by quality | 3.6 m | 46 of 48 |
| Kalman filter with simple errors | 2.8 m | 48 of 48 |
| **Kalman filter with slow errors for each receiver** | **1.7 m** | **48 of 48** |

With all quality figures wrong by a factor of two, the chosen method still gave 1.8 to 1.9 metres. This is a simulation. Real receivers share some errors, which no merging can remove, so the gain will be smaller. Phase 13 must repeat the test with real recordings.

---

## 11. Overlay items

### 11.1 Classes

Items are sorted into 17 classes: Speed, Distance, Height, Position, Direction, Motion, Maps, Time, Body, Vehicle, Aircraft and drone, Water and wind, Camera, Laps, Charts, Text and pictures, and Custom. The full list of items is in [Inspiration.md, 6.8](Inspiration.md#68-overlay-items-by-class).

All classes are in the library from the start. The items of some of them come with later phases, and the library says so.

### 11.2 Measurement, style and look

An item has three independent parts:

- **Measurement:** what it shows and from which source.
- **Style:** how it shows it, such as digits, dial, bar, arc, tape or chart.
- **Look:** colours, font, panel, shadow and size of details.

Any single measurement works with any suitable style, so every new style benefits all measurements. A few items, such as the G-meter and the artificial horizon, have a design of their own.

Looks are collected in design families. One choice changes the whole overlay, and single items can differ. This was decided in [D12](#28-decisions):

- **Dark or light:** a panel is dark with light text, or light with dark text. Both let the video shine through a little. Dark is standard.
- **Accent colour:** the user chooses the colour of needles, bars and icons. Orange is standard.
- **Like real instruments:** variants with the look of metal, glass and printed scales come later.

**A style gets a measurement, a look, a width and a height.** It prepares everything that stays the same once. For each frame, only the number and the needle are new, which takes about 1 µs. All styles follow these rules:

- **Nothing leaves the given space**, so items in a grid never touch each other.
- **Nothing is ever cut off,** because half of a number says something else. A text that is too long is drawn smaller.
- **Only the value moves.** Name, unit and marks stand still, and so does the last digit of a number.
- **Items of the same size match.** Only the shape of the space decides where the texts go, not what they say. In a space that is less than 1.6 times as wide as high, the unit goes below the number.
- **Numbers on a scale never touch.** If there is too little room, only every second, fifth or tenth is shown, so those that are left are still round.
- **A needle never hides the name, the number or the unit.** These have the lower third of the dial for themselves.
- **A bar begins at zero.** A slope downhill therefore goes the other way than one uphill. Sound is the exception: 0 decibels are the loudest sound that can be recorded, so its bar begins at the quiet end.
- **A scale suits the whole recording.** It has round ends and never changes while the video is played. One reading in a thousand may lie beyond each end, so that a single mistake does not decide. Speeds are checked more closely ([9.3](#93-calculated-values)).
- **Everything can be read in front of any picture.** This is tested in front of white, the most difficult one. The contrast is at least 4.5 for texts, and at least 3 for needles and bars.

### 11.3 Placement

Sizes are given in units of 1/1080 of the picture's shorter side. The same layout therefore looks the same in 1080p and 4K.

| Mode | How it works |
|---|---|
| **Free** | Anywhere. Snaps to the middle, margins and other items. Holding Command switches snapping off. |
| **Grid** | Fills whole cells, always the nearest ones. Starts with 16 × 9 cells for wide pictures and can be changed. The cells are seen while an item is moved. |
| **Set positions** | Top left, top middle, top right, middle left, centre, middle right, bottom left, bottom middle, bottom right. Items in the same position are stacked with even spacing. |

- Changing mode does not move the item. The mode is chosen in the toolbar and decides about the next item that is added or moved. Each item remembers how it was placed.
- **Places are measured from the nearest edge or from the middle,** in each direction. So an item in a corner stays in its corner on a video of another shape.
- **A stack begins at its edge,** so the first items stay where they are when another one is added. In the middle, the items are around it. When a column is full, the next one begins beside it. The distance between two items is 24 units.
- The mouse chooses one of the nine positions, each a ninth of the picture, and the place in the stack. This does not change which items are in front elsewhere.
- Two positions at the same edge can touch each other if they have a lot of items. The user sees this and can move some.
- An item is put where the mouse lets it go. It is only moved if it would be cut off at the edge.
- **An item that comes close to a line is pulled to it:** the middle, the thirds, the edges and the margin of the picture, and the edges and the middle of other items. 7 points are close, in a small window as in a large one. Lines show what it was pulled to. It never leaves the picture.
- The command "Show Guides" always shows the thirds and the safe margin. The finished video never has these lines.
- The items belong to the project, and are on all of its videos.
- When the picture changes from wide to vertical, items keep their set position, grid items find new cells, and free items keep their distance to the nearest edge or to the middle. **Nothing is cut off there:** an item that would be partly outside is moved just enough, and one that is wider or higher than the picture is drawn smaller. Its real size is kept for the other videos.
- A safe margin of 5 % is on from the start and can be changed.

### 11.4 Missing data

Where nothing was measured, a gauge stays where it is and shows 0. The user decided this ([D13](#28-decisions)), so that an overlay never has a hole in it. This is 0 in the unit that is shown, and not the absolute zero of temperature. A sound shows the quiet end of its scale. An item can also be set to disappear, to show a dash, or to keep its last value for a chosen time. With a dash, a dial has no needle and a bar is empty. The library shows which items the loaded data can fill, so nobody has to guess if a 0 was measured.

### 11.5 Timing

Items can appear and disappear at chosen times with a fade. Gauges follow the data and not the picture: if one picture stays for a long time, as in a time-lapse, they go on moving. Needles and bars move with every picture that is drawn. Numbers change less often, so that they can be read. How often depends on what they show: a speed changes 4 times a second, and the time of a sport at least 10 times. Each item can be set differently.

---

## 12. Drawing

### 12.1 One drawing engine

Preview, playback and export use the same code. The only differences are the picture size and the colour space of the destination. A test compares a preview frame with the exported frame.

**The same display list always gives exactly the same picture.** Letters, photos and memory from earlier frames are used again, but they never change a single number. This was tested with everything that can be drawn, in random order and in different sizes, compared with an engine that had not drawn anything before.

A display list becomes a picture in three stages:

1. **Plan.** `DrawingPlan` works out where everything is in pixels, leaves out what nobody would see, and joins neighbours that can be drawn at once. This needs no graphics processor, so tests can read the result.
2. **Write.** The plan becomes commands. This is done for the next frame while the graphics processor still draws the last one. Up to three frames are on their way at the same time, and each has its own memory. They start in order, but a later one can be finished first. An export therefore waits for its frames one by one.
3. **Draw.** The graphics processor draws the whole frame in one go, and the video is the first thing in it (12.7). If the picture goes to a file, the finished light is also turned into the numbers of that file (12.5). A group that is faded or cut off gets a layer of its own. Layers exist only in the small, fast memory inside the graphics processor, so they need no other memory and nothing is copied. Six can be open at the same time. Groups that are nested deeper are drawn without a layer, so elements in them that cover each other shine through.

For 850 elements in twelve groups, planning takes 0.02 ms and writing 0.01 ms.

### 12.2 Display lists

An item does not draw. It returns a display list: "a ring here, a needle at 132 degrees, the text 47 there". This has two advantages. Item logic is tested by reading the list, without comparing pictures. And the engine can sort and combine everything into a few efficient steps.

- Everything in the list is made of five things: simple shapes, outlines, text, pictures, and groups of these. A group can be moved, turned, scaled, cut off and faded as a whole.
- Only what can be seen gets into the list. A value that is missing in the recording can therefore never reach the graphics processor, where it could paint over the whole picture.

### 12.3 Shapes

Rings, bars, needles, panels and lines are calculated for each pixel on the graphics processor. Edges are therefore smooth at every size, and there is nothing to prepare when a value changes.

The graphics processor has to know how much of a pixel a shape covers. It uses short formulas that treat an edge as straight within a pixel. For straight edges, this is exact at every angle. Curves are almost straight along such a short way, and pixels at round corners and ends are cut into four strips to be sure. A test compares all this with a slow but exact count, for random shapes of every kind. At the edges, the difference is less than 1 % on average and less than 8 % in the worst pixel, which nobody can see. Lines and dots that are smaller than a pixel become fainter by the right amount.

**Everything can move by less than a pixel.** No place is rounded to whole pixels, so slow movements are smooth. They also need exact edges. With simpler formulas, a hairline at 45° became up to 31 % brighter and darker while it moved, and a small dot 9 %. A test therefore moves every kind of shape in small steps. The light of hairlines and dots now changes by less than 4 %, and that of larger shapes by about 1 % or less. This costs hardly any time: twelve dials in 3840×2160 take 0.80 ms instead of 0.79 ms.

Everything else, such as icons, the area below a chart, and later the surfaces of a map, is an outline. It is drawn in the same way as letters, which is explained in 12.4. We first planned to divide areas into triangles and to smooth them with four samples per pixel. That would need four times the memory and give coarser edges.

**Pictures with their own colours,** such as logos and emoji, are turned into light once and then kept. For every pixel, the graphics processor calculates the average of exactly the area behind it. Thin lines in a small picture therefore never flicker, and pictures move as evenly as shapes. Pictures that are shown larger than they are become soft, without visible steps.

Averages of many points take time, so smaller copies are prepared as well. A pixel uses one of them when it would otherwise see 16 points next to each other. Compared with the exact average, single pixels of small emoji then differ by up to 3 %. If the copies were used from 4 points on, it would be 18 %. This is only done for pictures with more than a million points, because reading so much memory would take longer than all the rest of a frame: a logo with 4,096 × 4,096 points takes 0.2 ms instead of 3 ms. A picture that fills all of 3840×2160 takes about 1.3 ms. No side has more than 4,096 points. Larger pictures are made smaller.

### 12.4 Text

- Core Text chooses and places the letters, so all languages work.
- In scripts such as Arabic and Hindi, the letters of a word overlap. They are joined into one shape. Otherwise, half-transparent text would have a dark spot wherever two letters meet. This takes up to half a millisecond for a new word, and the word is then kept.
- Letters are drawn from their outlines. The graphics processor calculates exactly how much of each pixel a letter covers, so text is sharp at every size and angle, and it can move by any fraction of a pixel. Only turned letters are approximated a little: at about 45°, their light changes by up to 2.5 % while they move. Tests compare this with Core Graphics and Core Text. For shapes, no pixel differs by more than 2 %. For whole lines of text it is 3 %, and most of that comes from Core Text, which rounds the places of letters.
- Each letter is prepared once and reused. Its area is divided into cells of 6 to 12 pixels, so that each pixel only looks at the few curves near it. This takes 10 to 40 µs, and is only done again when the letter is drawn at twice or half the size. Even a frame full of new letters needs only about 1 ms for it. Nobody can see the moment when it happens: a test lets a text grow past it, and no pixel changes by more than 0.2 %.
- Digits have equal width in every font and script, so nothing moves when a number changes. Many fonts have such digits, but not all. We therefore arrange each text with the widest digit in place of all others, and then put each digit in the middle of its place. Zapfino has a single shape for 00, so 40 once looked like 4. A digit that merges with itself is therefore never used for the others, and a test checks every installed font. A new number no longer needs Core Text, which also makes it faster: 3 µs instead of 6 µs, and 9 µs instead of 135 µs next to Arabic words.

Emoji are the exception. Apple's font holds them as pictures, not as outlines, so they are drawn in the way that 12.3 explains. They keep their own colours, and are as transparent as the text around them. The largest pictures in the font have 160 × 160 points. In 4K, this is 7 % of the height, and larger emoji get softer. Couples with two colours of skin come in two halves that both hold the heart between them. They are joined, like connected letters.

The usual way is to draw every letter once as a small picture and copy it from there. We compared both with twelve large items in 3840×2160. All text of a frame took 0.13 ms from outlines and 0.02 ms from pictures, and the goal for the whole frame is 4 ms. Pictures have to be made again for every size, angle and fraction of a pixel, and this work would come in the middle of playback. Outlines never cause such a stop, so they are the better choice for us.

### 12.5 Colour

- All drawing happens in linear light with 16-bit precision and a wide colour range.
- The numbers that a file needs are calculated in a last step, in the colours of sRGB or Display P3. In 3840×2160 this takes 0.02 ms for an almost empty picture and 0.3 ms for a full one. Tests compare the result with Apple's own conversion.
- Transparent files can be written with either kind of transparency, premultiplied or straight, and the file states which.
- Standard and HDR video (HLG and PQ) are supported. In HDR, white graphics are placed at the recommended 203 nits, so they do not glare.

HDR is added in phase 6, when it can be compared with real HDR video. Apple's own conversion also puts white at 203 nits. For strong colours in HLG, however, it differs from the published standard (ITU-R BT.2100), so both have to be tried.

Editing programs do not all blend half-transparent pixels the same way. Soft shadows can therefore look slightly different there than in our preview. This is checked with the programs you use.

### 12.6 Effects

Shadow, glow, outline, gradient, and a panel that blurs the video behind it. Blur is not possible in a transparent export, because the video is not there. The app then uses a plain panel and says so.

### 12.7 The video behind the overlay

Video and overlay are drawn in the same step. The graphics processor reads the video directly from the memory of the decoder, also in the packed form that decoders prefer. Nothing is copied or converted before, so a frame in 3840×2160 with twelve gauges needs only 0.8 ms on the graphics processor. The video alone needs 0.5 ms.

**Colours look like in QuickTime Player.** Every video states what its numbers mean: how brightness and tints are made from red, green and blue, which red, green and blue these are, and how much light a number stands for. What a video does not state is taken as in HD video.

- The curve of HD video needed a closer look, because macOS itself is not consistent. Apple's player shows it with a power of 1.961 and a straight line for dark colours. A plain layer on the screen uses 2.4 for the same picture, which is darker. We follow the player.
- A test compares every kind of number, every curve and all colours with Core Image, which reads them in the same way as the player.
- The tints of a video have only a quarter of its points. They are placed where the video says that they are, so edges get no coloured borders.

**Turned, cropped and stretched video.** A decoder hands over pictures as they are stored. The step that draws them also turns them, cuts off what nobody shall see, and gives the pixels their shape. Every pixel is calculated only once, so nothing gets blurred. When a video is shown larger, the edges that were cut off do not shine in. A test lets macOS write 15 real videos and compares every pixel with what macOS makes of them.

**Other sizes.** Each pixel shows the average of exactly the area behind it, as with pictures (12.3). Fine patterns therefore do not flicker when the video is shown smaller. When it is shown larger, it becomes soft, without visible steps.

**HDR.** Until item 6.10, macOS turns HDR video into normal colours before we get it.

---

## 13. Maps

### 13.1 What each map source allows

This is our reading of the published terms, not legal advice.

| Source | On screen | In exported video | Without internet | Conditions |
|---|---|---|---|---|
| **Apple Maps** | Yes | **No permission found** | No | Apple's developer agreement limits copying, storing and public display. The macOS licence forbids reproducing map images as separate files. Logo and legal link must stay visible. |
| **OpenFreeMap** | Yes | Yes, with credit | Small areas started by the user, up to 3,000 tiles and 50 MB each | At most four requests at once, and a program name in each request |
| **OpenStreetMap's own server** | Normal viewing only | No | No | Forbids loading in advance, offline use and automatic rendering, so we do not use it |
| **Map file imported by the user** (PMTiles) | Yes | Depends on the data. OpenStreetMap data: yes, with credit | Yes | |
| **Map server chosen by the user** | User's responsibility | User's responsibility | — | The app shows this clearly |
| **Natural Earth** | Yes | Yes | Yes, ships with the app | Public domain |
| **Mapterhorn** terrain | Yes | Yes, with credit for each source | Stored after first use | No usage limits stated |
| **AWS terrain** | Yes | Yes, with credit for each source | Stored after first use | |
| **Kartverket** | Yes | Zoom levels 12 to 20 contain data that needs separate permission | — | "© Kartverket". The service changes on 7 January 2027. Not used for now ([D10](#28-decisions)). |

### 13.2 Choice of sources

The app is for the whole world, so every standard source covers the whole world. Map services for single countries can come later.

- **Exports and overlay items:** OpenFreeMap or an imported file for the map, Mapterhorn for terrain with AWS as second choice, Natural Earth for the globe.
- **The GPS summary field:** Apple Maps, only on screen and only after permission. It gives a good map early, and it is the one place with satellite pictures. The field asks before the first map is loaded, and the map can be hidden again at any time. Apple's map loads by itself, without our own way to the internet. So only one file may use it, and the project checks make sure of that.

### 13.3 Map in 2D

Our own map engine reads vector tiles and draws them with Metal. Compared with ready-made picture tiles, this gives sharp maps at any size, our own colours, upright labels when the map turns, and one download for all styles.

Order of work: route without map, land and water, roads, buildings and areas, labels, styles.

- Follow the position, show the whole route, or show both.
- North up, or direction of travel up.
- Zoom chosen by hand or by speed.
- Route coloured by any measurement.
- Rectangular, rounded or round, with faded edges and opacity.

### 13.4 Map in 3D

- Terrain from open height data, with the map laid over it, adjustable height and light from the sun's true position.
- Buildings in 3D where the data has them.
- The route on the ground, or as a ribbon at its real height for flights.
- A camera that follows, circles or stands still. Its path is calculated in advance for the whole recording and kept above the terrain.

### 13.5 Globe

- Land, borders, day and night, and a thin atmosphere, from data that ships with the app.
- The route or several positions on the globe.
- A flight from the globe down to the start of the route.
- Positions are calculated with full precision near the camera, so nothing trembles when zoomed in.

### 13.6 Storage

Tiles are kept in memory and on disk with a size limit the user can change. Before an export, all tiles for the route are fetched and checked. If something is missing, the export says so before it starts.

Example: a straight 50 km route at 60° north, three tiles wide at the most detailed level, needs about 125 tiles. That is far below the limit.

### 13.7 Credits

- Credit is drawn on every map automatically and cannot be hidden by accident. The export repeats it as text that can be copied into a video description.
- OpenFreeMap asks for "OpenFreeMap © OpenMapTiles Data from OpenStreetMap".
- Terrain credits are collected from the sources actually used.

### 13.8 Privacy

A map request shows the map server roughly where the video was recorded. It holds only the address of the map tile and the name of the app. macOS would add the user's language to every request, so the app replaces it. Nothing is kept that lets a server recognise the user. The app explains this before the first request and works without maps if the answer is no.

---

## 14. Preview and playback

1. The screen asks for a new picture.
2. The app takes the video frame that is due at that moment from its own queue. It knows which one of the recording it is.
3. Every item is asked what it wants drawn at the exact time of this frame.
4. Metal draws video and overlay together in one step.

Video and overlay can therefore never be out of step, and the "current values" field shows the values of the frame that is visible.

- Play, pause, one frame at a time, faster and slower, in both directions, and a loop between two points.
- Full screen, and a second window for another display ([16.15](#1615-a-window-only-for-the-video)).
- The overlay alone on a checked background ("Show Only the Items", ⇧⌘O). The squares are drawn instead of the video, in the same step. So half-transparent parts look here as they are, and it costs less than the video.
- When paused, a new picture is drawn only when something changes.
- Drawing runs on its own thread, so a busy interface does not disturb playback (14.4).

### 14.1 How a value finds its picture

Apple's player can tell which picture belongs to a moment, and when it appears. This is not enough. By itself, it states wrong times above 72 pictures in a second. With a video composition, the times are right, but when it plays backwards, the stated time is the *end* of the picture. After a quick change of speed or direction, nobody can tell whether a picture is from before or after it. In our trials, a picture was then taken for its neighbour in two to three of a hundred looks. And now and then, the player goes on handing out the old picture after a jump, although the new one was decoded long ago.

**So the app keeps the pictures itself.** macOS lets an app put an object of its own between the decoder and the screen. Most apps use it for effects. Ours leaves every picture as it is, finds out which one of the recording it is, and lets it wait in a queue. As soon as the picture is due by the clock of the player, the drawing takes it from there, together with its number. The list of all pictures (7.1) has the exact time. Everything that is shown is taken from this time. Nothing is copied, because the pictures stay in the memory of the decoder. If nobody looks, those that are overtaken are dropped. In 3840×2160 at 60 pictures in a second, the app needs 10 % of one processor core for all this. A plain player that is only asked for its pictures needs 7.5 %.

**Wrong pictures are noticed.** After a jump, macOS now and then hands over an old picture. But every picture knows for which moment it was decoded. Forwards, this is its start. Backwards, it is exactly the moment for which the player asks. If this does not fit, the old picture stays on the screen, and the jump is repeated.

**A stop needs more care.** The player prepares pictures ahead, and after a stop they are too old. So the queue is emptied. But macOS can even hand over such a picture after it has said that the next jump is finished. This happens about once in 10,000 stops, so nobody would ever find out why a wrong picture flashed up. And a picture that was decoded backwards only knows its end, which is also the start of the next one. So an old one could be taken for its neighbour. Without our help, this happened about once in a thousand quick changes.

So after every stop, the player first goes to the very first picture of the recording. Until this one has come, no picture counts. No other picture ends where it starts, and everything older has come before it. Only this order matters. It does not matter how long anything takes, or how busy the Mac is.

**The screen never goes back to an older picture.** The next picture is always chosen for a moment that lies a little ahead, because drawing takes time. If a film gets slower, this moment is less far ahead. Then the picture before would come back for an instant. But every picture leaves the queue as soon as it is taken, so it cannot come back.

**Every picture is seen at its time.** Up to normal speed, each picture came and went within 0.1 ms of when it should, in seven kinds of recordings and in both directions. At twice the speed, some came up to 7 ms late, and at four times the speed up to 18 ms. After a pause in the middle of a recording, the second picture can be 46 ms late, because the player asks for it late.

With this, nothing was wrong and nothing got lost in 227,000 looks at five kinds of recordings: with even and varying rates, cut, with pauses, in two files, forwards and backwards, at up to four times the speed, and with 72,000 rounds of wild jumps, starts and stops. In each look, the number that is painted in the picture was read from what was really drawn. It also held when the app was stopped by force again and again, for up to 0.6 seconds.

### 14.2 What Apple's player needs from us

Tried on macOS 27.3 with numbered pictures:

- All files of a recording are put into one sequence, at exactly the times that the rest of the app uses. The composition follows the times of the pictures. In a pause it has a rhythm of its own, with 600 steps in a second.
- **The files may store their pictures in different ways.** Size, shape and turn do not matter. Every picture arrives as it is stored, and we turn, crop and stretch it (12.7).
- **It only decodes pictures if there is somewhere to put them.** So the player has a video output, but nobody ever asks this one for a picture.
- **It always needs an answer.** Two files can be a billionth of a second apart, because times are rounded. If there is nothing at that moment, our object gives the last picture back, which nobody sees. After an error, the player would stop asking.
- If a recording begins with a pause, the first picture is shown from the start.
- **Sound** of the same kind shares one track, because every track is work for the player. The sound of a file ends with its pictures. Otherwise it would push the sound of the next file away.
- Each opened recording has a player and a queue of its own. So a picture of one can never be taken for one of another.

The player itself makes mistakes. Each of them was seen in our trials, most of them only now and then:

| What macOS 27.3 does | How often | What we do |
|---|---|---|
| It was played backwards, stopped and sent somewhere else. When it plays forwards again, it shows no more pictures. | 1 of 90, with six videos at once 1 of 16 | It goes forwards for an instant before the jump |
| It was played towards the end. Then a step back near the end does nothing. | Always | Every jump after playing goes over the first picture of the recording |
| After a jump, an old picture comes, or none. | 12 of 20 right after opening, 1 to 4 of 100 after quick stops | The jump is repeated, up to five times |
| It was stopped within the first picture while it played backwards. Then no picture comes there any more. | 1 of 4 | A repeated jump goes over the second picture |
| A jump to the moment where the player already is does nothing. If the picture had been refused there, it would never come. | Always | It goes a millionth of a second further |
| After a stop, pictures that were prepared before flash up. | 1 to 2 of 10 | The queue is emptied. The picture that is seen stays until the right one comes |
| After a jump, it goes on handing out the old picture until the video is played again. | 1 of 6,000 quick changes, if the Mac is very busy | It is never asked for a picture. Our own queue has the right one |
| It says that a jump is finished, and only then asks for a picture from before the stop. | 1 of 10,000 | No picture counts until the first picture of the recording has come |
| It is started before a jump has ended, and never shows anything. | 1 to 8 of 100 if the start of the video is damaged | The start waits for the jump |
| Backwards, it hands over the picture before a pause only when the pause is over. | Always | Our list knows that this picture lasts through the pause, so it is seen from there |
| Backwards, it asks for the next picture at a wrong time if this comes in less than 1/600 second. | Always | A jump ends 0.002 seconds after the start of a picture |
| At the end, the last picture is left out. | Now and then | The player goes to the last picture |
| A video has ended, and is started again somewhere else. It stops at once. | 1 of 3000 | macOS may not stop at the end. We do this |
| A player is given up before it has prepared its video, because the user goes through the list quickly. Then the whole app crashes. | 1 of 3000 | We always wait until it is prepared, even if nobody needs it any more |
| A disk does not answer, or is gone. The pictures stay away, but the clock goes on, and nobody is told. | Always | We notice it, and ask the disk ourselves (14.6) |

The user sees nothing of all this, because the picture before stays until the right one is there. While a video is played, one of 60,000 pictures was an old one. It is not shown, and the next one follows at once.

Only when more than 240 pictures had to be shown in a second were some left out, which no screen can show anyway.

**Backwards, a video can look less smooth.** A camera stores a complete picture only now and then, and for the others just what has changed. The player keeps at most 16 pictures from one complete picture to the next, whatever their size is. GoPro's sample videos have a complete one every 8 to 12 pictures, so all of them are seen. With one in 28, the player shows 34 pictures in a second at normal speed. With one in 60, it shows 16. None of them is wrong, and single steps reach every picture.

### 14.3 How long a jump takes

Measured in the finished form of the app, with a video in 3840×2160 at 60 pictures in a second, until the new picture can be drawn:

| Jump | Typical | Slowest |
|---|---|---|
| Anywhere | 17 ms | 28 ms |
| To the next picture | 5 ms | 16 ms |
| To the one before | 8 ms | 29 ms |
| Ten pictures ahead | 12 ms | 23 ms |
| Ten pictures back | 20 ms | 36 ms |
| To the next picture, at the same moment as the stop | 36 ms | 45 ms |
| To the next picture, 0.15 seconds after the stop | 9 ms | 16 ms |

The way over the first picture costs about 15 ms. The player takes it by itself after each stop, so the user normally does not wait for it.

### 14.4 How the pictures reach the screen

**A thread of its own draws them.** Before each picture of the screen, macOS calls this thread, hands over the place for the picture, and says when it will be seen. The thread takes the video picture that is due then, asks the overlay for the same moment, and draws both in one step. The interface is not involved. In a test, it is blocked while a video is played, and the video goes on as before.

**The interface only leaves notes.** It says what is drawn onto the video, and how large it is. Only the newest note counts, so nothing piles up while the size of a window changes. In return, the thread tells if it is still preparing, if the right picture is seen, or what went wrong.

The interface can also ask at any time which picture this is, for the time below the video. After a jump, the old picture is still seen for a moment, but it does not count any more. Otherwise its time would flash up. While a video is played, the thread only tells ten times in a second that there is another picture, because every change is work for the interface ([16.14](#1614-playing)). The drawing never waits for this, so the values on the video follow every picture.

**A call that macOS forgets loses no picture.** About once in 1,500 pictures of the screen, macOS does not call, and a second link of our own trial is not called either. At first, a picture of the video was lost then in every second trial of ten seconds. Now a picture that is at most 40 ms late is still seen, and the next ones catch up, because the screen shows more pictures than the video has. If it does not, for example at twice the speed, only the newest picture counts. On a screen that is exactly as fast as the video, there is no time to catch up. Then the picture can stay up to 40 ms behind the sound, which nobody notices. Older pictures are skipped, so the video never falls further behind. What waits since before a jump never counts.

**It rests when nothing changes.** Then macOS does not call either. A bell wakes the thread when there is a new note, or when the player has got a new picture. It draws 3.5 ms later. Before the thread looks at anything, it remembers how often the bell has rung. So nothing that comes in between is overlooked.

- If the graphics processor has too much to do, a picture is left out, and the next one is on time again. An export waits instead, because it may not leave out anything.
- If something cannot be drawn, the picture before stays, and the interface is told. It is tried again as soon as something changes.
- Every opened recording has a screen of its own. The old one can stay until the first picture of the new one is really seen, so nothing flashes. Preparing the graphics processor for it takes 28 to 42 ms the first time, and less than 1 ms afterwards, because macOS keeps the programs. It happens while the player opens the file, which takes longer.
- When a recording is closed, its last picture is often still being drawn. The thread waits for it before it lets go of the memory. Metal does not do this by itself: in our trials, the graphics processor then read commands that belonged to another picture already.
- macOS can stop calling at any time, for example when the display goes to sleep. So while the thread waits for a call, it also looks once in a second if it is still needed.

**The memory of the decoder is prepared only once.** A decoder writes its pictures into about 30 pieces of memory in turn. Before the graphics processor can read a piece, macOS has to prepare it. While the Mac saves power, this takes almost a thousandth of a second. At first, we did this for every picture, and it was more than half of all work for drawing. Now a piece stays ready until it was not used for a second. macOS follows the same rule with the pieces themselves, so the app never keeps memory that the decoder has given back. After a pause of a second, it keeps nothing.

Reading what a picture states about its colours was slow as well. Apple's newest functions for it turn everything into Swift's own types, although we need only four words. Asking for these four is ten times as fast.

| Work of the drawing thread for each picture | At first | Now |
|---|---|---|
| Letting the graphics processor read the memory | 0.87 ms | 0.06 ms |
| Reading the colours | 0.16 ms | 0.02 ms |
| Everything | 1.15 ms | 0.43 ms |

**What macOS tells about the screen is not always right.** We compared it with the pictures of the window that macOS really puts together:

| What we tried on macOS 27.3 | What happens |
|---|---|
| Asking when a picture was seen | After a quarter of a second without a new one, macOS says "never", although the picture is there: 15 of 15 times |
| The same, while AirPlay shows the display on a television | It always says "never". So the app must not depend on this |
| A new size for each picture, up to 3840×2160 | All of them are seen, and the next picture has the new size already |
| When a picture is seen | 30 to 40 ms after the call, as macOS says in advance |
| Drawing before the video is in a window | The picture is there as soon as the window shows it |
| A video that is hidden | macOS goes on calling, about 48 times in a second. So the interface must say that there is no place for it |
| A window that is covered by others, or put away | Two calls in a second, or none |
| Other apps open and close windows all the time | Now and then, macOS gives no app a place to draw for 0.71 to 0.74 s. The picture stands still, and about 44 pictures are skipped. It happened to two processes at the same moments. Pausing the link, a new link, and asking for the place ourselves did not help: 3 of 3 times, the question itself took as long. So nothing can be done in the app. An export does not need the screen |
| Work that waits behind a finished picture | Nobody is told that the picture is finished until the waiting is over. macOS ends it after four seconds |

Measured in the finished form of the app, with a video in 3840×2160 at 60 pictures in a second and 40 shapes on top, in a real window on a screen with 72 pictures in a second:

| What | Result |
|---|---|
| Pictures that were left out, or drawn twice | None of 260, with 2560×1440 and with 3840×2160 pixels on the screen |
| The same with a number in each of 600 pictures, and the same number in the overlay, in 3840×2160 at 59.94 pictures in a second | Video and overlay always belonged together. All 599 pictures after the first one were drawn in each of 8 rounds in a row, with all cores busy |
| Work for the processor | 16 % of one core: 4.5 % for drawing, and the rest for the player |
| The same at twice the speed | 21 % of one core |
| The same while nothing changes | 0.1 % |
| While the size changes all the time | A picture for each one of the screen, and nothing is left out. 33 % of one core |
| From the first note to the first picture that is seen | 22 to 35 ms |
| Memory while playing, with 1280, 2560 and 3840 pixels across | 125, 217 and 370 MB |

### 14.5 At the end of a recording

When a recording has ended, its last picture stays ([16.14](#1614-playing)). In phase 4, the next one in the list followed by itself, with a pause of about 0.07 s. To make the pause so short, it was opened in advance, and macOS had to decode its first pictures already. The user does not want this, because the videos of a project can be different rides, or several views of the same one. So all of it was taken out again. If it is ever wanted as a choice, it is in the history of the project (4.27).

### 14.6 When a disk does not deliver

External disks go to sleep, and need some seconds to wake up. They are pulled out, or their connection breaks. Apple's player does not tell any of this. No more pictures come, but its clock goes on, and it says that all is well. When the disk answers again, the video goes on where the clock is, and everything in between was never seen. A jump ends without a picture.

So the app looks four times in a second if the pictures still come. If one is due, and nothing at all has come since the last look, the app reads the missing pictures from the disk itself. What happens then depends on the disk:

| The disk | What the app does |
|---|---|
| It does not answer within a quarter of a second | The video stands still at the picture that is seen, or at the last one that has come if the window is hidden. If the user has gone somewhere and nothing has come from there yet, it is this place. It waits there. As soon as the disk answers, it goes on with the next picture, as fast as before |
| It says that a part of the file cannot be read | The video stops at the picture that is seen, and the reason stands in its place. Everything that can be read can still be reached |
| It delivers everything | The player is left alone, because the reason is another one. A picture can be damaged, or the Mac is busy |

A recording is only over when its last picture has come. If this picture is missing when the clock comes to the end, the disk has to answer first. Otherwise, the recording would seem to be over although its end was never seen.

macOS also tells when a disk is gone. Then the app reads the last byte of each open file. If this fails, the file is closed, and the list shows the warning ([16.11](#1611-missing-videos)). Each file is asked on its own, so nobody waits for a disk that does not answer.

**Ejecting a disk** is different, because macOS refuses it as long as any app has a file open there. Apple's player keeps even the smallest film open, also while it stands still. But macOS asks every app before it ejects a disk, and waits up to ten seconds for the answer. In this time, the app closes the videos on this disk in all projects, and gives up their players. Apple's player needs up to a tenth of a second to close its files. So the app only agrees when none of its files is open there any more. With a disk image, the whole took 0.2 seconds, and it worked at the first attempt.

- The question comes on a queue of its own, so the window goes on working.
- If nothing is open on the disk, the app agrees at once.
- If videos are just being added or opened, the disk is busy until that is done. After five seconds, the app agrees anyway. Then macOS tells the user that the disk is in use.
- If the disk stays because of another app, the videos open again when the user returns to this app.
- An export that writes to the disk must not be cut off. Then the app will refuse, and give the reason (item 6.27).

Tried with videos on a disk image, in 3840×2160 at 60 pictures in a second:

| What we did | What happened |
|---|---|
| The disk did not answer for 3 s at normal speed, for 5 s backwards, and for 8 s at twice the speed | No picture was left out |
| The disk was pulled out while the finished app played a video | The reason was there after 0.25 s. Four seconds later, the disk was connected again. The video was back 0.1 s after that, at the same place |
| The same, but the player had to find out by itself | It takes 1.75 s, because macOS had read so much in advance |
| A jump to a place that cannot be read | The reason is there after 0.4 to 0.5 s |
| All was well: 60 starts at up to four times the speed in both directions, and 300 quick jumps, some of them on a Mac that was fully busy | The disk was never asked |
| All was well: 736 videos were played to their end at up to four times the speed in both directions, 120 of them on a Mac that was fully busy | The last picture had come in time, except once. So nobody has to wait at the end |

Real disks can behave differently. This still has to be tried.

### 14.7 With large real recordings

On 1 January 2027, the app's own classes for reading and playing were tried with 71 recordings of a HERO9, 5.5 TB in total. They are joined from their chapters, up to 277 GB and six hours long, and lie on an external hard disk. Nearly all have 3840×2160 pixels, 50 pictures in a second, and about 100 Mbit/s.

| What we tried | Result |
|---|---|
| Opening | All 71, without a single damaged piece of telemetry |
| 426 jumps to any place, 355 to one close by | All of them ended at the right picture |
| Playing for 4 s in each recording, and for a minute in three of them | No picture was left out, and in the three long runs, there was never more than 33 ms between two |
| The last three seconds of six recordings | Every picture is seen, also the last one |
| Backwards at normal speed | About every third picture is seen. These recordings have a key picture only once in a second, and macOS keeps 16 pictures of each such group |
| Four times as fast, or backwards | Often pauses of 1 to 2.8 s. The disk is fast enough, but the player asks too late. From the internal disk, there are no pauses |
| The same, while the app reads ahead | No pause in 10 of 10 tries. Without it, there was one in 10 of 10 |
| The highest speed | In 20 of 69 recordings, it is a mistake of the GPS: up to 1,802 km/h, while 99 of 100 readings are below 40 km/h |
| Recordings without any speed | Two. One lasts for 3 s, and in the other one the camera never found its satellites. They have no dial |

So four things were done before the interface is discussed: 4.30 to 4.33 in [Todo.md](Todo.md). They are described in the next sections.

### 14.8 Reading telemetry while a video is played

A video can be shown as soon as its structure is known. For this, the app only reads the first and the last piece of telemetry. They tell which camera it was, and which part of a recording the file holds. All 71 real recordings were recognised in this way.

The rest is read while the video can be seen already. But a hard disk serves whoever asks most. With eight requests at the same time, a video stood still for up to 11.5 s. So the app gives way to its player:

| What the player does | Pieces that are read at the same time |
|---|---|
| It opens a recording, plays, jumps, waits for the disk, or reads in advance (14.9) | 1 |
| It stands still | 8 |

This changes at once, also in the middle of a recording. It counts for the recording that is seen, and for one that is being opened.

| Other ways that were tried | Why not |
|---|---|
| The lowest priority of macOS for the whole work | The video is not disturbed. But macOS then also holds back the work if the disk is fast: an hour of telemetry took 0.75 to 6.4 s instead of 0.05 s, and more than two minutes on a busy Mac |
| The second lowest one | The video is not disturbed, but the telemetry takes four times as long |
| Two requests at the same time | The video paused in one of two tries |
| A lower priority only for the requests to the disk | No benefit was seen, but another program used the disk during this trial |

On a disk that nobody else used, a recording was played for 20 s in each try, while the telemetry of another one of 76 to 94 GB was read:

| Pieces at the same time | The video | The telemetry |
|---|---|---|
| 1 | No pause in 4 of 4 tries | 74 to 134 s |
| 8 | Pauses in 4 of 4 tries, up to 6.2 s | 20 to 25 s |

There is a price. If a video is played right after a jump while telemetry is still being read, it takes 2.2 to 3.6 s until the picture moves, instead of about one. With eight pieces, it took 4.8 to 7.9 s.

### 14.9 Ready to play

Apple's player only reads the next pictures when it is played. From a hard disk, the user would have to wait for a second or more after each press of the space bar. So when a video has come to rest, the app reads its next three seconds, and forgets them again. macOS keeps for a while what was read once, so the player gets it at once.

Tried with two long recordings on an external hard disk, from which another program copied large files at the same time. There were eight starts at different places for each way:

| How | A recording of medium length | The largest recording |
|---|---|---|
| Nothing is prepared | 0.19 to 1.7 s, once more than 4 s | 0.31 to 3.0 s |
| Apple's player prepares itself (`preroll`) | 0.04 to 0.12 s | 0.05 to 0.87 s |
| One second is read in advance | 0.09 to 1.5 s | Not tried |
| Three seconds are read in advance | 0.08 to 0.11 s | 0.08 to 0.13 s |

- The way of Apple is a little faster if all goes well. But it holds decoded pictures in memory, which the app would have to throw away before each jump. If it happens during a jump, in rare cases no picture ever comes again. And it was slower in its worst cases. So it is not used.
- The app only reads when nothing was missing at the last look, which is up to a quarter of a second after a jump. So a disk has nothing more to do while the user drags the slider.
- When the user goes somewhere else, it stops. If something cannot be read, nobody hears of it before the video is really played.

### 14.10 Fast and backwards from a slow disk

At four times the normal speed, a recording needs about 50 MB in a second. A hard disk delivers up to 200 MB. But Apple's player asks for each part when it is almost too late. So the video stood still for 1.2 to 2 s in 10 of 10 tries, both forwards and backwards.

Now the app reads in advance when a recording is played faster than normal, or backwards. It always stays as far ahead as the user sees in three seconds. It reads one piece after the other, each of up to 16 MB, as they lie in the file. In between, the player gets its turn.

Tried with a recording of more than two hours on an external hard disk, from which another program copied large files at the same time. Each line stands for four tries of 6 s:

| Speed | Longest time between two pictures | Until the picture moves, if the video has rested before | Right after a jump |
|---|---|---|---|
| 2× | 28 ms | 0.07 s | 0.20 to 0.21 s |
| 4× | 42 ms | 0.06 s | 0.38 to 0.39 s |
| −1× | 69 to 84 ms | 0.53 to 0.56 s | 0.21 to 0.67 s |
| −2× | 55 to 56 ms | 0.14 to 0.17 s | 0.46 to 0.56 s |
| −4× | 41 to 42 ms | 0.17 to 0.47 s | 0.46 to 0.60 s |

At four times the speed, the longest time between two pictures is the same as from the internal disk. At normal speed forwards, the player is good enough alone, so nothing is read twice.

---

## 15. Export

### 15.1 Video

| Purpose | Format | Notes |
|---|---|---|
| **Transparent overlay** (standard) | ProRes 4444 in `.mov` | Fast. Large files. |
| Transparent, small | HEVC with transparency in `.mov` | Slower. Mainly for Apple's own programs. |
| Without transparency | HEVC on green, blue or black | For programs that cannot read transparency |
| Picture sequence | PNG with transparency | |
| **Burned in** (standard) | HEVC, 8 or 10 bit, `.mp4` or `.mov` | |
| Burned in, for older devices | H.264 | |
| Burned in, for editing | ProRes 422 family or 4444 | |

Size, frame rate, quality or speed, and the part to export can be chosen. Sound is copied unchanged. Date, place and camera details are kept, unless a privacy zone hides them. Timecode is always written to `.mov` files.

### 15.2 What "separate" means

| Choice | Result |
|---|---|
| **A separate file** (standard) | The original video stays as it is. A transparent overlay file with the same length, frame rate and timecode lies next to it. |
| **A second track in the same file** | One `.mov` with both. Ordinary players show only the original. |
| **Subtitles** | Values as text that viewers can switch on and off |

**Can a player show both tracks together?** Not by itself, as far as we know. mpv can do it with this setting:

```sh
mpv --lavfi-complex='[vid1] [vid2] overlay [vo]' video.mov
```

mpv itself has not been tried. The same filter was tried in FFmpeg, and the colours were right only when the overlay was stored with straight transparency. The second track is therefore always stored that way.

### 15.3 How an export runs

1. The project is frozen as a snapshot. Editing can continue.
2. Before the start, the app checks missing data, map tiles, free disk space and possible overwriting.
3. Frames are read, decoded, drawn and encoded at the same time. At most three frames are in progress, so memory use stays level.
4. Long exports are written in parts. After an interruption, finished parts are reused. The parts are then joined without re-encoding.
5. The finished file is checked (15.4) and moved to its place. Until then it has a temporary name.

A cancelled export removes its own temporary files. The Mac is kept awake while exports run.

### 15.4 Checks after export

The app opens the finished file and checks length, number of frames, tracks, timecode and the first and last picture. A file that fails is reported and never presented as finished.

### 15.5 Data

GPX, TCX, KML, KMZ, GeoJSON and CSV, with a choice of source, part, rate and content. Original, cleaned or merged data can be exported, and the file states which. Fix type and DOP are included in GPX.

---

## 16. The window

**The interface stays simple.** The user has tried the first app and agreed to it ([D13](#28-decisions)). The parts that are not built yet are a proposal, and are shown to the user at the end of phase 5.

### 16.1 Layout

```
┌────────────────────────────── toolbar ───────────────────────────────┐
│ RECORDINGS   │                                        │ INFORMATION  │
│   video 1    │                                        │ ▾ Video      │
│   video 2    │                                        │ ▾ GPS        │
│              │          VIDEO WITH THE OVERLAY        │ ▾ Now        │
│ LIBRARY      │                                        │              │
│ ▾ Speed      │                                        │ or the       │
│   [dial]     │                                        │ SETTINGS of  │
│   [digits]   │                                        │ the selected │
│ ▾ Maps       ├────────────────────────────────────────┤ item         │
│   [2D map]   │ bar for playing                        │              │
├──────────────┴────────────────────────────────────────┴──────────────┤
│ TIMELINE   video clips · each data source · export range · timecode  │
└──────────────────────────────────────────────────────────────────────┘
```

- **The fields stand beside the video, not below it.** The first sketch had them below. But displays are wide and video needs the height, so every row below it would make the picture smaller. Only the timeline is better wide than high.
- **Every part except the video can be hidden and resized.** The list has the keys ⌃⌘S, and the information ⌥⌘I, as in other apps. Both also have a button at the top of the window.
- **The app remembers it.** A new window looks like the one that the user changed last. macOS only restores windows that were open when the app was quit, so the app keeps the widths itself.
- The information appears and disappears at once, without sliding. In trials, SwiftUI still reported the old state while the panel slid. So a second press within about a quarter of a second was lost.

**Built so far** are the video, the bar for playing it, the list of recordings, the library, and the panel for the information.

### 16.2 Fields

Each field can be closed on its own.

| Field | Content |
|---|---|
| **Video** | Camera, date, length, number of files, picture size, frame rate, format, highlights, the settings of the camera, and every sensor with its rate. Timecode follows in phase 8. |
| **GPS** | Quality grade, DOP, share with fix, start and end, distance, highest and average speed, and a small map. Height gain follows in phase 9. |
| **Now** | All values for the shown frame, updated during playback. Click a value to add it as an item. |

**What a file does not tell is left out.** In 71 real recordings whose chapters had been joined by another program, the date was missing in all of them. So the field about GPS shows the date that the satellites told. If a file has a date without a time zone, the field says so.

**The facts are there at once, and the sensors a little later,** because all telemetry has to be read for them. The receiver for satellites is at the top, since most items need it. Sensors that the app does not know are at the end, with the names that the camera gave them. Settings that it does not know are not shown, because they only have codes.

**"Now" follows the picture.** While a video is played, the numbers change four times in a second, because nobody could read more. Only about four seconds around the picture are unpacked for this, not the tens of millions of readings of a long recording. In a recording of 94 minutes, all 22 values are ready after 0.8 ms. They are the same as in the whole recording, also where one file ends and the next begins. A dash stands where nothing was measured, so the lines do not jump. A closed field does no work.

### 16.3 Library and dragging

- Each class is a field that opens and closes, and the app remembers which are open. Each item is a row with a small live picture. Classes without items say that they follow in a later version.
- **The small pictures are real.** The same program draws them as on the video, with the values of the video that is seen. They follow it, and change four times in a second while it is played. All 26 items together take 9 ms then, of which 3 ms are work for the processor. An item that is scrolled away, or whose class is closed, does no work.
- **Everything that items can show is read at once.** The disk needs nearly all of the time. In a recording of 74 minutes, all kinds together take 0.1 s more than the GPS alone, and 60 MB of memory. In one of 267 minutes, it is 0.4 s and 218 MB.
- The library stands below the recordings. The line between them can be moved. SwiftUI's own split view cannot be told where its line shall be, so a new window would not look like the last one. The app therefore has a line of its own.
- Items the data cannot fill are dimmed, with the reason in the help text. They can still be used. A receiver that never found a satellite has written values too, but they are all missing, so they do not count. Nothing is dimmed while the telemetry is still being read.
- Drag an item to the picture. While dragging, the nine positions, the grid or the guides light up according to the placement mode.
- **Dragging is never the only way.** Double-click, Return or the add button places the item in the first free position. The corners are tried first, then the middle of each edge, and the middle of the picture last, because that is where the video matters most. If something is everywhere, the item is put where it hides the least.
- A new item is selected at once, so that it can be adjusted.

### 16.4 Picture

Select, move, resize, turn, align, distribute, group, lock, hide, order, copy and duplicate. Every change can be undone, and the menu names it, for example "Undo Move Speed Dial".

- **The items on the picture are always the real ones,** also while they are moved. They are drawn by the same program as the finished video. The window only adds the frame around a selected item and the lines.
- **Everything can be undone, one step at a time,** and done again. The commands for items, the mouse and the keys all change the project in the same way, so nothing can be left out. A test makes 300 changes of all kinds, goes back to the beginning and forward again.
- However far an item is moved, it is one change. While it is being moved, nothing is saved.
- **The commands for items** are in the menus Edit and Arrange, and in the menu that opens at the mouse. The keys are those of other Apple apps: ⌘D, ⌘L, ⇧⌘F and ⇧⌘B. ⌫ removes, ⌘A selects all, and Esc selects nothing. They are for the items after a click on the video, and for the recordings after a click in the list.
- **Arrow keys** move the selected items after a click on the video. Free items go one unit, or ten with Shift. Items on the grid go one cell. In a stack, an item changes places with its neighbour, and goes to the next position from the end of a stack. However long a key is held, it is one change. If nothing is selected, the keys go through the pictures of the video, as before.
- **One step forward or backward is always seen.** Items that do not touch are skipped. The order has nothing to do with the place in a stack.
- **A locked item** cannot be moved or removed. It can be selected, and then shows a lock. A copy of it is not locked.
- **A hidden item** is not on the video, and a stack closes the gap. As there is nothing left to click, "Show All Items" brings back all of them, and selects them.
- A copy is a little closer to the middle, so that both can be seen. On the grid, this is one cell. In a stack, it is the next one.
- A click selects the item that is seen there. Shift or Command adds more. Only the keys of the click itself count, and not what the keyboard does otherwise. Command also switches snapping off, so an item is only taken away from the selection if it is not moved.


### 16.5 Settings

Only settings that affect the selected item are shown. The most used are first, and the rest are in groups that can be opened. With several items selected, shared settings are changed together.

The settings are at the top of the panel at the right, above the information about the recording. So far these are: style, size, unit, name, scale, font, decimals, and how often the number changes. Colours follow.

- **Everything has an automatic choice,** which depends on the recording and on the region. The panel tells what it is, such as "Automatic (km/h)". Only what the user has changed is stored.
- **A scale keeps its meaning.** If it reaches to 60 km/h and the user chooses miles, it reaches to 40 mph. Its ends are rounded, so that there is a number at both.
- If the selected items differ in something, the panel says "Mixed". Settings that mean something else for each of them are left out.
- A slider shows its effect at once, and is one change, however long it is moved. A text is one change too.
- **Fonts** are in a list in which each name is written in its own font. It has a field to search, and the arrow keys try one font after another while the video shows it. Only fonts that can show numbers are listed, which is 157 of the 176 on our Mac. A project stores the name. If the font is missing on another Mac, the panel says so, and the font of macOS is used instead.
- **The grid** has its number of cells at the top of the panel, while items are placed on it. It belongs to the project.

### 16.6 Timeline

The timeline is below the bar for playing, and belongs to the recording that is seen. It has times, a row with the files of the recording, and a row with a curve for each data source. So far the only source is the camera. Dragging a source to match it by eye follows in phase 8.

- **The curve helps to find a moment.** It shows the speed if it was measured. The user can choose anything else that the camera has measured. Each point of the curve shows the lowest and the highest value of its time, so a short peak is never lost. Where nothing was measured, there is a gap. The height is that of the scale of a gauge, so a mistake of the receiver does not make everything else flat.
- **Zoom** goes from the whole recording to single pictures, with two fingers, with the buttons, or with ⌘+, ⌘− and ⌘0. The buttons and keys zoom around the present picture, and two fingers around the mouse.
- A click goes to a picture, and holding the mouse button down lets the video follow.
- **The present picture stays in sight** while the video is played. If the user scrolls away meanwhile, the timeline stays there.
- **The part to export is marked with two handles** in the row of the video, or with I and O at the picture that is seen. What is left out is dimmed. While a handle is moved, the video shows the picture at which the part begins or ends. Both of these pictures belong to the part.
- Each recording has its own part. It is saved in the project, and every mark can be undone. If the start is put after the end, the old end is forgotten, and the other way round. If a file is put before others in a recording, or if the recording is divided, its marks are forgotten, because they would be at other pictures. If recordings are joined, the marks of the first one stay.
- It can be hidden with ⇧⌘T. It is as wide as the video, because the columns at the sides reach from top to bottom, as in Apple's own apps.
- **Only what can be seen is drawn.** An hour at the largest zoom would be four million points wide. macOS scrolls an empty space of this width, and the app draws the visible part above it.
- While a video is played, only the line for the present picture moves, and only when it gets at least one point further. In our trial, this could not be told apart from playing without the timeline (6.5 to 8.8 % of one processor core in both cases).

### 16.7 Menus and keys

Every command is in the menu bar. The standard keys are used: Space for play, J K L for speed and direction, I and O for the part to export, ⌥X to forget both marks, left and right arrow for one frame when no item is selected. [16.14](#1614-playing) describes the keys for playing.

### 16.8 Accessibility and language

- VoiceOver can read, select, move and resize every item on the picture.
- Everything works by keyboard alone.
- Reduced motion, increased contrast and light and dark appearance are respected.
- All text is prepared for translation from the start. English comes first, and more languages later. Numbers, dates and units follow the Mac's region. No text for the user stands in the code: each one has a name in the text catalogue of its module, so the compiler finds texts that are missing, and `ProjectChecks` finds those that nobody can translate or that nothing uses. [CONTRIBUTING.md](CONTRIBUTING.md#texts) explains how to add one.

### 16.9 Messages

A message says what happened, why, and what can be done. For example: "This video has no GPS data. HERO12 has no GPS receiver. Add a GPX file from a watch or phone to show speed and maps."

Every error in the app follows the protocol `ExplainedError`, which asks for all three parts. `ProjectChecks` demands it in every module, and demands that public functions state which errors they have. Cancelling is not a fault, so it gives no message.

### 16.10 Adding videos

- There are five ways: the menu, the button in the window, dropping files and folders anywhere on the window, dropping them on the symbol of the app in the Dock, and "Open With" in the Finder. The last two start a new project, unless one is still empty.
- Folders are searched with everything inside. Hidden files, and the content of apps, projects and photo libraries, are left out. A file that the user has chosen directly is always tried, whatever its name is.
- Videos are sorted by name, as in the Finder. The order does not depend on how they were selected.
- A project has each video only once. If a folder is dropped again, only its new videos are added. Copies are recognised too, also under another name.
- The parts of a long GoPro recording become one row, with the length of all of them and the number of files. A part that is added later goes to its place there ([8.4](#84-chapters-time-lapse-and-slow-motion)).
- All videos are added in one step, which can be undone. If the user cancels, none is added.
- Files that cannot be used do not stop the others. The app lists them with the reason, and files with the same fault share one message.
- **A video is never a document of the app.** macOS would otherwise save the project into it.
- The right to read a file is given back as soon as nothing uses the file any more. macOS gives an app only a limited number of such rights.

### 16.11 Missing videos

- A video that cannot be opened stays in the list, with a warning, the reason, and the button "Locate…". The File menu has the same command. The panel with files names the video, and begins where it was.
- **The user shows a place only once.** If it is a folder, all missing videos are looked for in it and in all folders inside, also under other names. Only files that are exactly as large as a missing video are opened.
- If the user shows another video, such as an edited version, it takes the place of the missing one. This can be undone.
- Missing videos that are dropped on the window come back to their old place in the list. They are not added again.
- **Everything is tried again when a disk is connected, and when the user returns to the app.** With a real disk image, the video was open 9 ms after the disk was there.
- **A video can also get lost while the project is open**, because its disk was pulled out. The list shows this at once, and the same reason stands in the place of the video. When the disk is back, the recording is seen again at the same place. It stands still there.
- **The user can eject a disk while its videos are open.** The app closes them first, and says so in the list and in place of the video ([14.6](#146-when-a-disk-does-not-deliver)). They come back like after any other disk was removed.
- If the user cancels while a project is being opened, the remaining videos say that they are not open, and have the button "Open".

### 16.12 Changing the list

- The user decides the order of the list. Each recording is played on its own ([16.14](#1614-playing)). The user drags rows to another place, or uses "Move Up" and "Move Down" in the Edit menu, which have the keys ⌃⌘↑ and ⌃⌘↓. If several rows are selected, they come together.
- Backspace, or "Delete" in the Edit menu, takes the selected recordings out of the project. **Their files stay on the disk**, so the app does not ask first.
- "Join Videos" and "Split into Files" are in the Edit menu too. A joined recording has the name and the place of its first part. When a recording is split, each file gets a row of its own, also if a camera has divided it.
- **Only videos with equally large pictures can be joined.** An overlay that fits one of them would not fit the others. A missing video must be found first.
- The menu that opens at the mouse has only commands that can be used. In the menu bar, the others are dimmed.
- Every change can be undone, and the menu names it, for example "Undo Remove 2 Videos".

### 16.13 Showing a recording

- The first recording is seen at once, or the one that was seen last if the project was closed before. When the user selects another one, that is seen instead. If several are selected, or none, the one that is seen stays. The list marks it with a filled symbol, and scrolls to it if it is not in sight.
- **Nothing flashes.** The old recording stays until the first picture of the new one is on the screen. With a video in 3840×2160 on the Mac's own disk, this takes 0.08 s. A wheel turns only if it takes longer than half a second.
- If the user goes through the list quickly, only the last recording counts. The others are given up at once.
- When a recording is removed, the next one is seen. So the user can go through a list, and take out what is not needed.
- The video is as large as possible, never distorted, and in the middle of a black area. It is drawn in exactly the pixels of the display, because an enlarged picture would blur the letters on it.
- If a recording cannot be seen, the reason stands in its place, with the same button as in the list.
- **A dial at the bottom left shows the speed that the camera has measured.** A new project begins with this item, so the user sees at once what the app does. More come from the library, and it can be removed like any other.
  - **The video does not wait for it.** From a slow disk, the telemetry of a long recording takes many seconds. The video can be played meanwhile. A small circle in the bar below it shows how much is read. The dial stands at 0 until everything is there. If it cannot be read, a warning stands in the place of the circle, and tells the reason.
  - The speed along the ground is shown, as in a car. If the camera only knows the speed in all three directions, it is this one.
  - Miles per hour are used where the region of the Mac uses miles, and kilometres per hour everywhere else.
  - The scale reaches to the fastest moment of the recording, rounded up, and never changes while the video is played. Mistakes of the receiver do not count. They were the highest speed in 20 of 69 real recordings. So the scale only reaches to speeds that were measured while the satellites were placed well (a dilution of 5 or less), and not further than 1.5 times the highest speed that was held for ten seconds without a gap. Instead of 1,802 km/h, one recording now ends at 70. The number still shows what was measured, until phase 9 filters the readings. If a very short sprint was much faster than everything else, the needle stays at the end of the scale for that time.
  - The scale does not end below 10. Otherwise, the needle would dance while the camera stands still, because no receiver is quite exact.
  - The needle follows every picture. The number changes four times a second, so that it can be read, and shows the speed at the start of this quarter of a second. So it does not depend on what was shown before, and an export has the same numbers. Both are at 0 where nothing was measured, for example before the camera has found its satellites, or if a video has no speed at all ([11.4](#114-missing-data)).
- **Each recording stays at its place.** When the user returns to it, or opens the project again, the same picture is seen as before, and stands still ([17](#17-project-files)).
- **The list can be hidden**, so that the video has the whole window. The command is in the View menu, with the keys ⌃⌘S that other apps use too.
- If a window is put away, or lies behind another one as a tab, its recording stays open. When it is closed, the app lets go of the video at once, although macOS itself can hold on to the window for a while.

### 16.14 Playing

The bar below the video has buttons, the time, a slider, the length and the speed. It is never on the video, because overlays are often at the lower edge. The menu "Playback" has the same commands, with the keys that people know from programs for editing videos:

| Key | What happens |
|---|---|
| Space | Plays at the chosen speed, or stops |
| L, J | Plays forwards or backwards at the chosen speed. Each further press makes it twice as fast, up to four times the normal speed |
| K | Stops |
| → ← | Stops, and shows the next picture or the one before |
| ↖ ↘ (Home, End) | Goes to the first or the last picture |

- **The speeds are 0.25, 0.5, 1, 2 and 4.** The choice counts for all recordings of the window.
- **Each press of an arrow key counts**, also if the picture before is not on the screen yet. If the key is held down, the pictures go by as fast as the key is repeated.
- While the user holds the slider, the video stands still and follows it. Then it goes on as before.
- **When a recording has ended, its last picture stays.** Nothing else is played by itself, because only the user knows which videos of a project belong together ([D13](#28-decisions)). The command "Play" starts the recording from its beginning.
- **If the disk of a video has to wake up, nothing gets lost.** The last picture stays, and a wheel turns. All commands work meanwhile. Then the video goes on with the next picture ([14.6](#146-when-a-disk-does-not-deliver)).
- **"Loop" (⇧⌘L) plays the marked part again and again**, or the whole recording if nothing is marked. It also works backwards. It never starts a video that the user has stopped, and the next recording does not start by itself either. The jump back is noticed after the last picture of the part, so a few pictures behind it can flash by.
- When the user selects another recording, the one before stops. A key that is pressed while the new one is being opened is not lost: it is played as soon as it is seen.
- When a window is closed, its sound stops at once.
- **The display stays awake while a video is played.** macOS does not do this by itself if an app draws the pictures.
- The time is written in hundredths of a second and never rounded up, so it is never ahead of the picture. It has the decimal separator of the user's region.
- After a jump, the time and the slider belong to the new picture at once, although the old one is still seen for some hundredths of a second.

**The keys only belong to the video if nothing else needs them.** They work without ⌘, and macOS asks the menu bar for an arrow key before it asks the window. So the menu leaves keys alone while a text is being written, also if this is the name in the title of the window. The same goes for keys in other windows, such as the one that opens files, and while a question has to be answered. Typing a letter does not jump to a recording in the list, as it does in other lists, because J, K and L are needed.

**A held key does not hold up the app.** For every key, macOS lights up the title of its menu, and lets the whole app sleep for up to 0.05 s to make sure that this can be seen. But the Mac can repeat a key every 0.03 s. So for a held key, our menu does the command itself. Eight repetitions now take 0.01 s, and took 0.41 s before. Keys that start or stop the video do so only once, however long they are held.

**The bar costs little.** While a normal recording is played, it needs 2.4 % of one processor core. In its first form, it needed 4.4 %, because the whole row was arranged again for each new time. Now the text changes on its own, and the knob of the slider only moves when it gets at least one point further.

---

### 16.15 A window only for the video

"Open Video Window" (⌥⌘V) shows the video once more, with its items and nothing else. "Show Video in Full Screen" (⌥⌘F) does the same and fills the display. So the user sees the result without making a file.

- **Both windows are alive.** An item that is moved in the project moves in the other window too. Everything can be done in the project while the video is large on another display.
- If there is another display, the window opens in the middle of it. Otherwise, it is in the upper right corner.
- Esc leaves the full screen. If the window was only opened for it, it closes then.
- All keys for playing work here too. The arrow keys always go through the pictures here, because no item can be selected.
- A bar for playing comes when the mouse moves, and goes with the mouse pointer after two seconds. It stays while the mouse is on it.
- The window is closed with its project, and it is not remembered. macOS never asks a question there.
- **Each window has a queue of its own for pictures** ([14.1](#141-how-a-value-finds-its-picture)), because two displays are never in step. Nothing is decoded or copied twice. Of two pictures that are seen at the same time, the newer one decides the time beside the video, so the time never goes back.
- With a real recording, a second window of 3840×2160 pixels raised the work from about 15 to 22 % of one processor core.

## 17. Project files

- A project is a document with the ending `.quickoverlay`. It holds the layout, settings and imported pictures. It does not hold the videos.
- For the user, a project is one file. In fact it is a folder with the text `Project.json`, so that pictures can lie beside it. The text is always the same for the same project, and people can read it. Version 2 of the text has the items. A project of version 1 gets the speed dial that was always shown then.
- The text states the version of its format. If a later version of the app has saved the project, the message says that an update is needed. A damaged project gives another message, and is never opened as an empty one. This includes a project that the app cannot have saved, for example because somebody has copied a part of the text by hand and two files now have the same identifier.
- **Videos are recognised by their content**, because cameras use the same names again and again. The project has the size of each file, and a fingerprint (SHA-256) of its index. The index holds the time of the recording and the size of every single picture, so two recordings never have the same one, but all copies do. It is read anyway when a video is opened. The fingerprint takes 0.3 ms for an index of 1 MB, and 13 ms for one of 40 MB.
- A video is looked for with a saved permission first, and then at its old place. A file that has the right name but another content is never shown instead. macOS lets the app see only what the user has chosen, so it cannot search other folders by itself. [Section 16.11](#1611-missing-videos) describes how the user helps.
- **The saved permission is a bookmark of macOS**, with less than a kilobyte for each video. It allows reading, but not writing, and works only for this app on this Mac. macOS looks at the old place first, and then for the file itself, whatever its name is now. A bookmark is made again when the file was moved, or replaced by a copy. Otherwise, the next move would not be noticed.
- New places are saved without asking the user, and undoing something does not bring back the old ones. Going back to an earlier version of the project does not either.
- A project contains the full path of its videos, and thus often the name of the user. Templates do not.
- **The project is saved without being asked**, about 15 seconds after a change and when the app ends, even if it has no name yet. Earlier versions can be restored through macOS.
- **The project remembers which recording was seen last, and where each one stood.** This is not a change, so it cannot be undone, and undoing something else does not touch it. Watching a video alone never saves the project, because of the pause described below. The places are written when the project is closed or the app ends, together with everything else that is new. If this is not possible, for example because the project is locked, nobody is asked. macOS asks a project before it is closed, but not when the app ends. So the app lets macOS wait for it then. It may not use a task for that: in a trial, the app never ended if something in a task had made it quit.
- It is written in the background, so that a slow disk does not hold up the window. It is read on the main thread, which takes 0.4 ms for 40 videos and 5 ms for 1,000. AppKit could also create documents on another thread, but Swift 6.4 then stops the app.
- **After every save, macOS holds up the window for 0.1 s.** It tells Spotlight about the file and waits for an answer, which does not come in time. This happens in every app with documents of AppKit, wherever the file is, and cannot be turned off. The app therefore does not save without being asked while the user drags something, but tries again 15 seconds later. The preview is not affected, because it is drawn on its own thread.
- **Every change is a step of its own that ends at once.** macOS usually ends a step with the next click, and only then notices that there is something to save. A video that arrives later could be lost that way.
- When a saved project is opened, it takes the place of the empty window from the start. A window in which something was done stays open.
- **On the Mac, a project is a document of AppKit.** SwiftUI has documents of its own since macOS 27, but in macOS 27.3 they can freeze the app. SwiftUI saves in the background and needs the main thread for it. If the main thread waits for the file at the same moment, both wait forever. This always happens when a project is duplicated, and sometimes when it is changed while it is being saved. The last changes are then lost. AppKit's documents do not have this fault. Only the small class `ProjectDocument` depends on them, so that an iPad version, or a later version of macOS, can use SwiftUI's.
- **Templates** contain items, placement and look, but no data, positions or file names, so they are safe to share. Font names are stored, not the fonts.

---

## 18. Concurrency

| Where | What runs there |
|---|---|
| Main actor | The interface and the project. Never file reading, analysis or drawing of frames. |
| Preview thread | Drawing in step with the screen |
| Actors | Files, telemetry, map tiles and exports, each protecting its own data |
| Parallel tasks | Several files, streams and tiles at once |
| Threads of their own | Work that waits for a disk |

- Only immutable values cross between them, and the compiler checks this.
- **The results of parallel tasks go through a stream.** A function can run on the actor that has called it, but in Swift 6.4.4, a task group inside such a function does not. If the group then changes data of the main actor, the app crashes, and the compiler does not notice.
- **Limited queues everywhere.** A fast step waits for a slow one, so memory never runs full.
- **Everything can be cancelled.** Closing a project stops its work. Cleaning up after a cancelled job cannot itself be cancelled.
- **Newest first.** While the user drags a slider or the playhead, outdated work is dropped.
- Progress is reported with `ProgressManager` from macOS 27. The interface observes it, so only the latest value counts. A file that cannot be opened counts as done.
- Four files are read at the same time. One needed 2.3 s for 24 recordings from an SSD, two 2.1 s, four and eight 1.5 s.
- Work is limited to the number of fast processor cores, and exports have lower priority than the interface. This also leaves some of Swift's shared threads free.
- **Work that must start at once does not depend on Swift's shared threads.** When all of them are busy, a concurrent queue does not start new work either, and a continuation does not return to the main thread. Both waited 300 ms in our test, until the threads were free. An actor on a serial queue of its own started and returned within 0.15 ms.
- **Apple's reader for videos blocks its thread.** `AVAssetReader` waits until a picture is decoded. When 16 videos were read at the same time, all of Swift's shared threads were waiting, macOS could not decode anything, and everything stood still for good. An export therefore reads on a thread of its own.
- **Text never uses all of Swift's shared threads.** Core Text asks a service of macOS for fonts, and the answer needs one of these threads. On our Mac with ten cores, ten tasks that looked for fonts at once waited forever in 8 of 8 trials, and nine tasks in none of 477. So the pictures of the library are prepared one after another, the overlay on the video has a thread of its own, and tests that use fonts take turns. The export has to follow this rule too.
- **A Mac app may normally keep only 256 files open.** The app raises this limit to 10,240 when it starts, because one folder can hold more videos than that. A test opens 5,000 files at the same time in the finished app.

---

## 19. Speed goals

All goals apply to the Mac described in section 3. A goal that cannot be reached is reported with the measurement and the reason. It is not removed quietly.

### 19.1 The app

These are measured in the phase where the function is built. Until then, only the numbers in section 3 are known.

| What | Goal |
|---|---|
| Preview of 3840×2160 at 60 frames/s with 12 items | No dropped frames |
| Drawing the overlay for one such frame | Under 4 ms |
| Opening the app until the window can be used | Under 1 s |
| Opening a 10-minute GoPro video with all telemetry | Under 1 s from the internal disk |
| Reading a CSV file with one million rows | Under 2 s |
| Moving an item | Follows the screen's own rate |
| Longest stop in the interface | Under 50 ms |
| Transparent ProRes 4444, 3840×2160 | At least 150 frames/s (encoder alone: 200) |
| Burned-in HEVC, 3840×2160 | At least 35 frames/s, or 55 with speed first (encoder alone: 41 and 66) |
| Memory while editing one 3840×2160 video | Under 1.5 GB |

**Starting, opening and memory** were measured on 1 January 2027 with optimised builds, on a Mac with an M4 and 16 GB. The recordings are 69 real ones from a HERO9, from 13 minutes to 6 hours, on an external hard disk with a turning plate. This is the slowest place that many people use.

| What | Internal disk, clips of up to 34 s | External hard disk |
|---|---|---|
| From opening the app until its window is there | 0.23 to 0.30 s | |
| Reading what is needed to show a video | Not measured alone | Typically 0.08 s, at most 0.28 s |
| Reading all its telemetry | 1 to 5 ms | 2.9 s for each 1,000 s of video: typically 16 s, at most 73 s |
| After that, until the first picture is there | 33 to 43 ms, once 199 ms | Typically 0.09 s, at most 0.8 s |
| Jumping to any picture | 1 to 16 ms | Typically 0.35 s, 95 of 100 within 0.8 s, at most 1.4 s |
| From "play" until the picture moves | 56 to 84 ms | Typically 1.1 s, at most 2.5 s. With 4.31: typically 0.1 s, at most 0.13 s |

| Memory of the app | |
|---|---|
| Without a video | 27 MB |
| With a recording of 50 minutes that stands still, in a window that is not seen | 87 MB |
| While a video in 3840×2160 is played with as many pixels on the screen | 370 MB ([14.4](#144-how-the-pictures-reach-the-screen)) |

So all goals are reached, but a slow disk shows two weak points:

- **The telemetry is scattered over the whole file,** one small piece for each second. The disk has to go to each of them, which takes about 3 ms, although eight are asked for at once. So the user does not wait for this any more ([14.8](#148-reading-telemetry-while-a-video-is-played)).
- **The player only begins to read the next pictures when it is played.** Neither our own checks nor its settings make a difference. So the app reads the next three seconds in advance while a video stands still, and the picture moves after 0.1 s instead of 0.85 s ([14.9](#149-ready-to-play)).

The places on the screen keep 16 bits for each colour. With 10 bits, they would need 100 MB less at 3840×2160, but they could not show HDR, and every drawing program would be needed twice.

**The longest stop in the interface** is 0.1 s so far, which is over the goal. It happens after each save, comes from macOS, and has not been avoidable. [Section 17](#17-project-files) describes when it can be noticed. Saving takes 0.11 to 0.12 s in total, both with 2 and with 1,000 videos.

**Drawing** was measured on 25 December 2026, with twelve gauges in 3840×2160 that all change in every frame. The time includes everything from the list to the finished picture.

| How | Typical | 95 of 100 frames | 99 of 100 frames |
|---|---|---|---|
| One frame right after the other | 0.8 ms | 1.1 ms | 1.3 ms |
| 60 frames/s, as in playback | 2.3 ms | 3.0 ms | 6.1 ms |

With a video in 3840×2160 behind the gauges, one frame right after the other takes 1.3 ms.

At 60 frames/s, the Mac saves power and works more slowly. The slowest of 600 frames took 8 ms, which is half of the time that a frame has. The graphics processor is busy for 0.4 ms of the 0.8 ms, or for 0.5 ms if the picture goes to a file. A test makes sure that a frame takes less than 1.5 ms when it follows right after another, which leaves room for the slower pace. Another one makes sure that no memory is lost: after 20,000 frames, the app uses as much as after 2,500.

Preview and export must use the same few pictures again and again. A new one in 3840×2160 for each frame would cost another 7 ms.

### 19.2 Basic functions

The speed tests check these in an optimised build. Each number is the best of seven runs, rounded because it varies a little. The goals leave room for slower Macs.

| What | Goal | Measured on 24 December 2026 |
|---|---|---|
| Finding a reading among one million, in any order | Under 100 ns | 10 to 20 ns, and 40 to 50 ns in an extremely uneven recording |
| Calculating a number between two readings | Under 100 ns | 30 to 50 ns |
| Calculating a position between two readings | Under 200 ns | 100 to 170 ns |
| Preparing the times of one million readings | Under 20 ms | 4.4 ms |
| Distance of one GPS step | Under 50 ns | 10 ns |
| Writing a number as text | Under 3 µs | 0.5 µs |
| Opening a video of ten minutes with all telemetry, if macOS still has the file in memory | Under 100 ms | 27 ms |

The last one uses an invented video with the sensors of a HERO9 and 36,000 listed pictures. Two real recordings of 13 and 21 minutes on an external SSD take 0.09 and 0.13 s with everything, so the goal of 1 s in section 19.1 is reached. The time of the first reading of a file from the internal disk was not measured by itself. From the network drive, chapters of 5 minutes take 3 to 6 s, and almost all of it is waiting for the drive. Asking macOS not to read ahead did not help there.

**Many files are faster than one**, because they are read at the same time. For a recording of two hours, the speed is there after 13 ms if it is in 22 files, and after 60 ms if it is in one. For everything that the camera has measured, it is 0.12 s and 0.5 s. Finding the recordings among 1,000 files takes 4 ms.

Three methods are more difficult than the obvious one. They stay only as long as they are much faster.

| Method | Compared with | Goal | Measured |
|---|---|---|---|
| Table for finding a reading | Binary search | 4 times faster | 11 times |
| Stored lowest and highest values for charts | Reading all values | 2 times faster | 4 times |
| Median by counting | Sorting | 4 times faster | 20 times |

---

## 20. Tests

### 20.1 Kinds

| Kind | Proves | Example of a fault it catches |
|---|---|---|
| Known answer | Correct results against published or hand-calculated values | Knots calculated from the land mile |
| There and back | What is written can be read again unchanged | GPX that loses fractions of a second |
| Rules for random data | Something always holds, for example that distance never decreases | A step backwards after a GPS jump |
| Damaged files | Thousands of broken variants give no crash and no endless loop | A length that points outside the file |
| Item logic | The right display list for given data | A needle that goes the wrong way below zero |
| Pictures | Shapes, text and colours look right within a small tolerance | Blurred digits, wrong transparency |
| Export | The finished file has the right frames, sound and timecode | An overlay one frame late |
| Simulation | Merging and matching find a known truth | Merging that is worse than the best receiver |
| Interface | The main tasks work from start to finish | Dropping an item that has no effect |
| Speed | The goals in section 19 hold | A change that makes drawing twice as slow |

### 20.2 What makes a test worth having

- It fails when the code is wrong. This is checked once for each important test, by breaking the code on purpose.
- It tests behaviour, not how the code is written inside.
- It has one reason to fail, and its name says which.
- No tests for simple storage, for Apple's own code, or to raise a coverage number.
- Its checks stand directly in a function, never inside a closure. Swift 6.4.4 numbers the closures of `#expect` and `#require` wrongly there. If two closures get the same number and the same type, both run the code of the first one, without any message. So a test can pass although it should fail. This was found in phase 4, when a test failed although the app was right. `ProjectChecks` now refuses it. 196 checks in older tests were moved out of their closures, and none of them had hidden a fault.

### 20.3 Test data

- Small sample files from GoPro's open project, used under its MIT or Apache licence with notice. All of their values are compared with what GoPro's own program reads. The complete sample videos are too large for the repository and were compared by hand.
- Files made by the tests themselves, with known values. macOS opens these videos too, and their telemetry has the form that GoPro has published. The invented sensors are never quite on time, like real ones.
- Examples from published format descriptions.
- Approved pictures of every style, drawn in front of an invented landscape. A test shows what has changed in them, but never replaces one. That is done by a person, as [CONTRIBUTING.md](CONTRIBUTING.md#pictures) explains.
- **Never real recordings with real places in the repository.** They are kept outside it and used for manual checks.

### 20.4 Speed of testing

The quick tests, and with them those for pictures, take less than a minute and run all the time. Export and speed tests are separate and run before an item is marked as done. Speed tests are skipped unless the build is optimised, and run one after the other. Tests never use the internet.

Tests inside the app run one after the other. They share one app, with one list of open projects, so they would disturb each other otherwise. The scheme of the Xcode project says so, and it costs about one second.

Some tests open a real window for a moment, in a corner of the display and hardly larger than a dot. macOS only asks an app for pictures if somebody could see them. These windows are seen even in front of an app that fills the whole display. The tests are skipped while the display is asleep or locked.

Tests inside the app that need pictures show a corner of the app's own window in the same way. The app takes its symbol out of the Dock for this, because macOS never shows the windows of other apps in front of an app that fills the display. If the display is asleep or locked, such a test gives up after five seconds and says why. This is no failure, but the test has to be run again.

### 20.5 Not automated

Real cameras, the look and feel, and other programs such as Final Cut Pro and DaVinci Resolve are checked by hand with a written list.

---

## 21. Documentation

Every declaration is documented, also private ones and tests. The text stands above the declaration, so that it is easy to judge if the code does its job and if it is still needed.

The format, with examples and rules for each part, is in [CONTRIBUTING.md](CONTRIBUTING.md#code-format). Everybody who writes code follows it.

---

## 22. Working method

### 22.1 The three tick marks

| Mark | When it is set |
|---|---|
| 1. **Started** | Before anything else, when work on the item begins |
| 2. **Tests started** | When the first test is written. For visual work, this is a written check. |
| 3. **Done** | When everything is finished, just before the commit |

An item is finished when all of this is true:

- All tests pass, and they have been seen to fail on broken code.
- Goals have been measured.
- The code is documented and reviewed, and all checks pass.
- These documents are up to date.

Each finished item gets its own commit. Work that is not in the list gets an item first.

### 22.2 Order of work

1. Write the test. See it fail.
2. Write the simplest code that passes.
3. Improve the code while the tests stay green.
4. Measure, if there is a goal.
5. Document, run all checks, review the change.

At the end of each phase, `production` is brought up to date, and you get a short report: what works, what was measured, and what is unsure. The next phase starts when you have agreed.

### 22.3 Checks

The commands are in [CONTRIBUTING.md](CONTRIBUTING.md#checks). All of them must pass before an item is done.

`ProjectChecks` is a small Swift program of our own that covers what Apple's tools miss. [Its page](Sources/ProjectChecks/ProjectChecks.docc/ProjectChecks.md) describes each rule and its limits.

### 22.4 Branches

| Branch | Holds | Updated |
|---|---|---|
| `development` | All work. For developers only. | With each finished item |
| `production` | The state after the last finished phase. It is what people see first on GitHub. From version 1.0.0, it holds the latest release. | At the end of each phase, when all checks pass |

[README.md](README.md) and [CONTRIBUTING.md](CONTRIBUTING.md#get-the-code) explain the difference to visitors.

### 22.5 Version numbers

| Version | Called | When |
|---|---|---|
| 0.1.1, 0.1.2, 0.2.1 … | Pre-release | While the app is being built. The second number is the phase. The third starts at 1 and goes up each time something in the phase has to be done again. |
| 1.0.0a, then 1.0.0a1, 1.0.0a2 … | Alpha | When all phases are done |
| 1.0.0b | Beta | When nothing important is missing |
| 1.0.0rc | Release candidate | When no known faults remain |
| 1.0.0 | Release | The first finished version |
| 1.1.0a and so on | Alpha | The next version. There are no pre-releases after 1.0.0. |

- The version is changed when the first item of a phase is started. `ProjectChecks` finds it if this is forgotten.
- The app shows the word in the second column behind the number, for example "0.1.1 Pre-release" and "1.0.0 Alpha".
- Apple allows only digits and full stops in an app's version. The number therefore never has letters. It is stored in Apple's field, and the word in a field of our own ([D11](#28-decisions)). The letters in the first column are used in the names of the downloads.

---

## 23. Licences

### 23.1 Our own code

QuickOverlay uses the Mozilla Public License 2.0. The full text is in [LICENSE](LICENSE), and every source file starts with the short notice shown in [CONTRIBUTING.md](CONTRIBUTING.md#code-format).

- Changes to our files must be shared under the same licence when the app is distributed. Other files in a larger work may have other licences.
- The licence allows distribution through the Mac App Store, as long as the source code is available.

### 23.2 Code and data from others

- GPL projects, and projects without a licence, are used for ideas only.
- Code under MIT, BSD, ISC and Apache-2.0 can be adapted. It is rewritten in Swift, and its notice is kept in [Notices.md](Notices.md).
- Map data has its own conditions (13.1).

### 23.3 The FIT format

FIT is Garmin's format and the most common one from sports watches and bike computers. Garmin's licence for its developer kit, which also covers the documentation, forbids passing on the material on terms that require source code to be shared. The MPL requires exactly that.

**We therefore write our own reader in a clean room, and use nothing from Garmin's kit.** This is decision [D1](#28-decisions).

1. **One session describes the format.** It uses real files, compared with GPX files of the same rides, and descriptions that do not build on Garmin's kit. It never opens the kit, its documentation, or code that was generated from them.
2. **The description says where each fact comes from.** A log lists everything that was read. Both are kept in this repository.
3. **Another session writes the reader.** It gets the description and nothing else.
4. **Each value is confirmed** with a FIT file and a GPX file of the same ride. Strava gives both for each activity. Speed and distance are not in its GPX files, so they are compared with what follows from the positions. A value that cannot be confirmed is shown as unknown, with its number.

**The limit of this method:** it lowers the legal doubt, but does not remove it. Garmin's licence calls its material confidential, and Claude, which writes the code, may have met descriptions of FIT in its training. Only Garmin or a lawyer can give certainty.

The app never writes FIT files.

### 23.4 Fonts, symbols and names

- **Fonts:** macOS allows installed fonts to be used to show and print content. Text is drawn as pixels, and font files are never copied into videos, projects or templates.
- **Apple's symbols** are licensed only for building apps. They are used in the app's own interface, never in overlay items. Items use icons we draw ourselves.
- **Genmoji and Memoji** may only be used privately, so items do not offer them.
- GoPro, DJI, Garmin and others are named only to say which files can be read.

---

## 24. Safety and privacy

- The app runs in macOS's sandbox and reaches only files the user has chosen.
- Internet access is used for maps only, and always through one object. `ProjectChecks` stops code that connects in another way. There is no account, tracking or advertising.
- Logs never contain positions, file names or personal details.
- Readers treat every file as possibly harmful (7.6).
- Downloads are stopped if they are larger than any piece of a map should be. A faulty server could otherwise fill the memory.
- Before the first export with a map or coordinates, the app reminds the user that the video can show where they live, and offers a privacy zone.

---

## 25. iPhone and iPad

Not planned now, but prepared:

- Everything except the folder `App/` is shared code and must build for iOS 27 in every phase.
- Mac-only functions, such as menus, the second window and the connection between a project and its file, are in `App/`.
- Views adapt to narrow windows, and all actions work without a pointer or a keyboard.
- Memory limits are settings, because phones have less memory.

---

## 26. Phases

Each phase ends with something that can be tried. The order puts the riskiest parts early.

| Phase | Name | What you can try | Done when |
|---|---|---|---|
| 0 | Groundwork | An empty app | All checks run on the empty project |
| 1 | Foundation | — | Time, units, positions and statistics give known answers |
| 2 | GoPro telemetry | — | All of GoPro's sample files are read correctly |
| 3 | Drawing | Pictures of a dial, digits and a bar | The pictures are approved |
| 4 | First app | Open a GoPro video, play it with a moving speed dial, save the project | Every frame is right in 4K at 60 frames/s with the overlay on |
| 5 | Fields, library and picture | Build an overlay by dragging | All tasks also work by keyboard |
| 6 | Export | **First useful version** | An exported frame equals the preview |
| 7 | More data files | GPX and others in and out, DJI subtitles | Files survive there and back |
| 8 | Time and timecode | Match a watch to a video, repair timecode | Known shifts are found, unclear ones are reported |
| 9 | Cleaning and calculated values | Clean data, laps, privacy zones | Known answers |
| 10 | All overlay items | The full library | Each item is approved |
| 11 | Maps in 2D | Maps in the overlay | Credit is always visible, and export works offline after loading |
| 12 | Maps in 3D and globe | Terrain and globe | Smooth in preview |
| 13 | Several sources | Several dots, merged tracks | Merging beats the best receiver in every simulated ride, and is tried on real recordings |
| 14 | More cameras | More files open directly | Each camera is confirmed with a real file |
| 15 | Templates and many files | Ready layouts, many videos at once | A new user makes an overlay without help |
| 16 | Release | Version 1.0 | The final list is complete |

---

## 27. Risks

| Risk | What we do |
|---|---|
| Our own map engine is the largest single part | It is built in small steps, and a route without a map is useful from the first one |
| Camera files differ from their descriptions | Real files are needed (D5). Nothing is called supported before it is confirmed. |
| Merging helps less with real receivers than in simulation | Real test in phase 13. "Prefer" and "fill gaps" remain as alternatives. |
| The overlay slows down the preview | Measured in phase 4, before more is built on top |
| Transparent video looks different in editing programs | Both kinds of transparency, and tests with the programs you use |
| A free map service changes or stops | Imported map files work without it, and the source can be changed |
| HEVC with transparency is slow | ProRes 4444 is standard |
| `AVAssetWritingPlanner` is new and not yet tried by us | An early trial in phase 6. If it fails, we write the parts ourselves. |
| Terms for maps or formats change | They are read again before release |

---

## 28. Decisions

Answered on 23, 24 and 25 December 2026.

| No. | Question | Decision |
|---|---|---|
| **D1** | How do we handle the FIT format, which conflicts with the licence? | We write our own reader from independent sources, in a clean room. The method is in [23.3](#233-the-fit-format). |
| **D2** | May Apple Maps be shown only on screen, while exports use open map data? | Yes |
| **D3** | What does "separate" mean when embedding in the video? | A separate transparent file, or a second track in the same file. What players do with it is described in [15.2](#152-what-separate-means). |
| **D4** | How will the app be given to others? | Download from GitHub, checked by Apple (notarised). The Mac App Store comes later. The Apple Developer membership is in place. |
| **D5** | What is used for testing? | Recordings from a GoPro HERO9 Black, and rides from the older of Bosch's bike apps on an iPhone. Some of its values come from the bike and some from the phone. What its files hold is described in [7.5](#75-separate-data-files). Some of the videos were recorded during these rides, so that matching them can be tested too. No recording goes into the repository. |
| **D6** | May the Metal Toolchain be installed? | Yes. Installed. |
| **D7** | Which identifier does the app have? | `com.jackalworks.quickoverlay` |
| **D8** | Which languages does the app have? | English first, more later |
| **D9** | Which branch does the work go to? | `development`. See [22.4](#224-branches). |
| **D10** | Are Norwegian maps from Kartverket offered? | Not now, perhaps later. The app is for the whole world, so the standard map sources must cover the whole world. |
| **D11** | Where are the letters in versions such as 1.0.0a stored? Apple allows only digits and full stops in its version field, and the App Store refuses anything else. | Apple's field holds the number, such as 1.0.0. A field of our own holds the word that is shown behind it: `Pre-release` before 1.0.0, then `alpha`, `beta`, `release candidate` or `release`. |
| **D12** | How do the gauges look? | As in the approved pictures: dark panels, with orange as the accent colour. This is the standard. The accent colour can be changed, and light panels can be chosen (5.27). Variants that look like real instruments come later (10.37). |
| **D13** | When are the details of the interface decided? | Decided at the end of phase 4, with a working app. The window is fine so far, and stays simple. The app is for overlays and not for editing videos, so it has no volume control. Four times the normal speed is enough. A recording stops at its end (5.28), and the project remembers where each one stood (5.29). Numbers change as often as suits what they show (5.30). Gauges show 0 where data is missing (5.31). |

---

## 29. Sources

**Apple:** [Developer Program License Agreement](https://developer.apple.com/programs/apple-developer-program-license-agreement/), [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/), and the licences and programming interfaces installed with macOS 27.3 and Xcode 27.3

**Swift:** [Swift 6.4](https://www.swift.org/blog/swift-6.4-released/)

**Telemetry:** [GPMF](https://github.com/gopro/gpmf-parser), [CAMM](https://developers.google.com/streetview/publish/camm-spec), [GPX 1.1](https://www.topografix.com/GPX/1/1/), Bosch's newer bike app: [export](https://help.bosch-ebike.com/au/help-center/asset-asf-00128) and [news about FIT](https://www.bosch-ebike.com/au/news/update-for-the-ebike-flow-app-05/2023)

**Units:** [NIST Special Publication 811](https://www.nist.gov/pml/special-publication-811/nist-guide-si-appendix-b-conversion-factors/nist-guide-si-appendix-b8)

**Distances and directions:** [Algorithms for geodesics](https://ar5iv.labs.arxiv.org/html/1109.4448), its [test set](https://zenodo.org/records/32156) and [GeographicLib](https://github.com/geographiclib/geographiclib-c), all by Charles Karney

**Maps:** [OpenFreeMap terms](https://openfreemap.org/tos/), [OpenStreetMap tile policy](https://operations.osmfoundation.org/policies/tiles/), [OpenStreetMap attribution](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines), [PMTiles](https://github.com/protomaps/PMTiles/blob/main/spec/v3/spec.md), [Mapterhorn](https://mapterhorn.com/data-access/), [AWS Terrain Tiles](https://registry.opendata.aws/terrain-tiles/), [Natural Earth](https://www.naturalearthdata.com/about/terms-of-use/), [Kartverket](https://www.kartverket.no/api-og-data/vilkar-for-bruk)

**Players:** [mpv manual](https://mpv.io/manual/stable/)

**Licence:** [MPL 2.0](https://www.mozilla.org/en-US/MPL/2.0/) and its [questions and answers](https://www.mozilla.org/en-US/MPL/2.0/FAQ/)
