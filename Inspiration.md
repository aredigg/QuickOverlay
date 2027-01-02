# Inspiration

This file lists the projects that were studied before QuickOverlay was planned, what each one does, and everything in them that is worth bringing into QuickOverlay.

- How QuickOverlay will be built: [Implementation.md](Implementation.md)
- The work list: [Todo.md](Todo.md)

The survey was done in December 2026. Dates below are the last change seen in each project at that time.

**Contents**

1. [How licences decide what may be used](#1-how-licences-decide-what-may-be-used)
2. [The six starting projects](#2-the-six-starting-projects)
3. [More overlay programs](#3-more-overlay-programs)
4. [Telemetry readers](#4-telemetry-readers)
5. [Map and globe projects](#5-map-and-globe-projects)
6. [Catalogue: everything worth adding](#6-catalogue-everything-worth-adding)
7. [What is recorded inside the files](#7-what-is-recorded-inside-the-files)
8. [Lessons from the other projects](#8-lessons-from-the-other-projects)
9. [What QuickOverlay can do better](#9-what-quickoverlay-can-do-better)

---

## 1. How licences decide what may be used

QuickOverlay uses the Mozilla Public License 2.0. That decides how each project can help:

| Mark | Licence of the project | What we do |
|---|---|---|
| **Ideas** | GPL-3.0, or no licence | Look at what the program does, then solve the same need our own way. Never copy code, layouts, icons, images or test files. |
| **Adapt** | MIT, BSD, ISC or Apache-2.0 | Code may be studied and rewritten in Swift. Its copyright notice and licence text must then be kept in the project. |
| **Not used** | Any | Not opened at all. The reason is given next to the project. |

A file format is a fact, not code. When a GPL program is the only place a format is described, the format is confirmed against real files instead of translating that program's code.

---

## 2. The six starting projects

### 2.1 gopro2gpx by juanmcasillas

<https://github.com/juanmcasillas/gopro2gpx> · Python · GPL-3.0 · **Ideas** · September 2026

**What it does.** Reads the telemetry track in a GoPro video and writes GPX, KML and CSV files. It has a command line and a small window in English and Spanish. It needs ffmpeg and ffprobe.

**Worth adding**

- GPX, KML and CSV from one run.
- An option to skip points recorded without a GPS fix.
- Reading a saved raw telemetry dump, not only a video.
- Tolerance for new and damaged stream names. HERO13 added `CSCM`, `PRJT`, `LOGS` and `GPS `, and some names are not valid text.
- Correct timing when the GPS runs at different rates, such as 18 readings a second.
- A view of every raw label, which helps when a new camera appears.

### 2.2 gopro2gpx by zoellner

<https://github.com/zoellner/gopro2gpx> · C · no licence · **Ideas** · November 2020

**What it does.** Uses GoPro's own parser to write one GPX file from a recording. Its author tested it with a HERO7 Black only.

**Worth adding**

- Finding the other chapter files of the same recording by name (`GH010177.MP4`, `GH020177.MP4` and so on) and joining them.
- A choice to handle one file only.
- Fewer points on export. It writes three a second; QuickOverlay should let the user choose.

### 2.3 GPStitch: website and program

<https://gpstitch.romancha.org> and <https://github.com/Romancha/GPStitch> · Python with a web interface · GPL-3.0 · **Ideas** · December 2026

**What it does.** Puts a visual editor on top of gopro-dashboard-overlay (2.5). It runs as a local web server and needs Python and ffmpeg.

**Worth adding**

- **Two ways to work:** a quick mode with ready layouts, and an advanced mode with a drag-and-drop editor.
- A live preview while settings change.
- DJI drones through `.SRT` files, and DJI Osmo Action cameras with GPS stored in the video.
- Any other camera together with a GPX, FIT or SRT file.
- Vertical video, with the rotation found automatically.
- **A GPS quality check before export.** It reports the share of points with a fix, the lowest, highest, mean and median DOP, a grade from "excellent" to "no signal", and plain warnings.
- Templates that can be saved and loaded.
- The same settings applied to many files.
- **One GPX for many clips from the same trip.** Each clip starts at the right distance on the odometer.
- Exports that run in the background with progress shown.
- Smooth motion: values are calculated between GPS readings, and maps move by fractions of a pixel.
- A font list where each name is shown in its own font.
- Overlay-only export with transparency.
- **Three sync modes:** automatic, "use the file's own times", and manual.
- **Time zone repair.** Some cameras write local time where the standard asks for UTC. GPStitch tries the computer's time zone, then every possible offset, then the file date, and tells the user which one it used.
- A "switch to manual" button already filled in with the best guess.
- Timecode, sound and metadata kept in the exported file.

**Do differently.** Smooth motion takes GPStitch about twice as long. QuickOverlay always draws at the video's own frame rate, on the graphics processor.

### 2.4 pygpmf by alexis-mignon

<https://github.com/alexis-mignon/pygpmf> · Python library · MIT · **Adapt** · February 2024

**What it does.** Extracts GPS tracks from GoPro video in three clear steps: raw stream, GPS blocks, usable values.

**Worth adding**

- The same three steps, so raw data can always be inspected.
- GPX that keeps the fix type, the DOP, and both 2D and 3D speed for each point.
- The track saved as a picture.

### 2.5 gopro-dashboard-overlay by time4tea

<https://github.com/time4tea/gopro-dashboard-overlay> · Python · GPL-3.0 · **Ideas** · August 2026

**What it does.** The most complete open command-line tool. It draws dashboards described in XML and needs ffmpeg. Besides overlays it can join, cut and rename GoPro files and convert them to GPX or CSV.

**Overlay parts it offers**

| Part | Settings worth having |
|---|---|
| Text, date and time | Font size, alignment, colour with opacity, free date format |
| Value and unit | Any measurement in any unit, decimals or a format, a special format for pace |
| Icon | Size, colour |
| Bar and zone bar | Lowest and highest value, colours, outline, zero mark, highlighted ends, four zones |
| Chart | Any measurement, time before and after now, highest and lowest value shown |
| Compass and compass arrow | Colours, text size |
| Moving map | Size, zoom, opacity, rounded corners, turns with the direction of travel |
| Journey map | The whole route at once, line width and colour, marker style |
| Moving journey map | The whole route, following the position |
| Circuit map | The route's shape without a map behind it |
| Gauges | Marker, round with needle, arc and ring, each with start angle, length, direction, number of sections, range marks |
| Airspeed and motor speed | Limits and coloured ranges |
| Frame | Clips what is inside, with outline, rounded corners, background, opacity and faded edges |

**Measurements it offers:** heart rate, cadence, power, speed (measured), speed (calculated), temperature, gradient, altitude, distance since start, distance since last point, azimuth, course, latitude, longitude, acceleration, acceleration per axis, gravity per axis, pitch, roll, yaw, respiration, front gear, rear gear, distance per stroke.

**Also worth adding**

- About 30 map styles.
- **Privacy zone:** nothing is drawn near a chosen place, such as home.
- **Two ways to combine a GPX file with the video's own data:** add only what is missing, or replace what is there.
- GPS filters: highest DOP (10 by default), highest speed (60 km/h by default) and an area limit.
- Time-lapse and TimeWarp recordings.
- Overlays made from a GPX file alone, without video.
- Units that change for a whole layout at once, including mixes such as kilometres with feet.
- Parts of a layout that can be switched off by name.

**Do differently.** It updates the dashboard 10 times a second whatever the frame rate, and layouts are written by hand.

---

## 3. More overlay programs

### 3.1 CamHUD

<https://github.com/pingpongshow/CamHUD> · Swift · MIT · **Adapt** · December 2026

The closest relative: a free, native Mac app with 103 gauges in 10 groups, 24 gauge styles and 24 ready layouts. It supports macOS 15 and later. Its own notes say that no real camera footage has been tested yet.

**Worth adding**

- **A gauge is a measurement plus a style.** Any single measurement can be shown in any style.
- The gauge picker shows every gauge with sample data and fades those the user's files cannot fill.
- A warning mark on any item whose data is missing.
- Only settings that affect the selected gauge are shown.
- Automatic sync, in this order: compare speeds, compare clocks, use the video's date. It refuses to guess when there is no clear match.
- Sync by dragging a graph, by naming a moment, by lining up starts or ends, or in steps of one frame.
- Laps found where the route first repeats, plus sector lines and "use best lap only".
- Units for the project, for a measurement, or for one gauge. The narrowest choice wins.
- Moving pictures: rotate, scale, reveal, compass, slope, lean and G-force, with the user's own images.
- A clip playing inside a gauge.
- Snap to the middle, margins and other gauges. Hold a key to move freely.
- A second preview window for another display.
- An export queue that runs while editing continues.
- Transparent ProRes 4444, transparent HEVC, picture sequences, and a green, blue or black background.
- Exports that never replace a file by accident and leave nothing behind when cancelled.
- A timecode track in the exported file.
- Sensor axes that can be changed for a camera mounted sideways.
- CSV with column names and units recognised, including Garmin flight decks.
- Short lists of common problems and what to try.

### 3.2 OVRLEY

<https://github.com/spirokai/OVRLEY> · Rust with a web interface · GPL-3.0 · **Ideas** · December 2026

Runs on Mac, Windows and Linux and has more than 50 widgets.

**Worth adding**

- The preview and the export use the same drawing engine.
- Rolling charts with up to five values in one graph.
- Gauge shapes: straight, arc, racing-game arc and corner gauges, each as a bar, a fill or segments, with gradients.
- Lap log with best lap and live time difference. Single laps can be switched off without changing the file.
- A splits table that updates live.
- Dive logs, with a depth profile and the decompression ceiling.
- Heart rate zones.
- Video and telemetry as separate tracks on a timeline.
- Start time read from the file name when nothing better exists.
- Data that starts after the video does.

### 3.3 OpenLap

<https://github.com/LaurensVR3/OpenLap> · Python · GPL-3.0 · **Ideas** · December 2026

Made for motorsport, with 18 gauge types.

**Worth adding**

- Automatic sync that compares movement in the picture with measured G-force, and marks each result as "automatic" or "set by the user".
- A second data file lined up by engine speed, G-force, speed or altitude.
- Finish line and sector lines drawn on the map.
- Any lap compared with a reference lap: live difference, traces, and the reference lap's own video side by side.
- Export of this lap, the fastest lap, every lap as its own file, or the whole session, with extra seconds before and after.
- A second camera lined up by its sound.
- Four themes that every gauge follows.
- Extra channels in a file that appear automatically as choices.

### 3.4 Smaller projects

| Project | Licence | What it does | Worth adding |
|---|---|---|---|
| [Cyclemetry](https://github.com/walkersutton/Cyclemetry) | MIT · **Adapt** | Cycling overlays from GPX, FIT and TCX | Template gallery, ProRes 4444 for editors |
| [gpx2video](https://github.com/progweb/gpx2video) | GPL-3.0 · **Ideas** | Overlays from GPX, TCX, CSV or GoPro data | Average and highest speed so far, text and raw dumps, pixel shape and rotation handled, national map services |
| [GPS Overlay on Video](https://github.com/peregin/gps-overlay-on-video) | MIT · **Adapt** | Cycling dashboards, Java | The route on a map beside the video while syncing, slope shown on climbs |
| [Ride Studio](https://github.com/pgodlews/ride-studio) | MIT · **Adapt** | Cycling, running and hiking editor | Four matching design families, photos on the timeline, a made-up demo ride, reads FIT without Garmin's kit |
| [Drone Path](https://github.com/MrManny/drone-path) | MIT · **Adapt** | Flight maps from DJI video, and a 3D replay on real terrain with buildings and trees | Launch and landing places hidden within a chosen radius, map credit drawn into every exported frame, steady speed readout, a library of flights that can be searched by place |
| [FlightTrace](https://github.com/DropzoneNinja/flighttrace) | None · **Ideas** | Native Mac app for paramotor flights, drawn with Metal | Instruments as separate parts with one shared protocol, rotate handles, airspeed, altimeter and G-meter |
| [GoPro Map Overlay](https://github.com/trek-view/gopro-map-overlay) | MIT · **Adapt** | A small map inside the picture | Map size as a share of the picture, smaller for 360° video |

### 3.5 Commercial programs

Studied from their public pages only.

**[Telemetry Overlay](https://goprotelemetryextractor.com/telemetry-overlay-gps-video-sensors)** has the widest range of all, with more than 100 gauges.

- Gauge families for motorsport, flying, sailing, diving and camera data.
- General styles that take any value: dial, tape, digital, arc, scope.
- The route coloured by speed, altitude or another value.
- A 3D map with tilt, stronger terrain and lighting.
- Patterns: saved layouts that can be reused.
- Custom gauges from streams the program does not recognise.
- A plain coloured background when transparency is not possible.
- Export queue, and fade in and out for each gauge.

**[RaceRender](https://racerender.com/RR3/Features.html)**

- Several cameras in one picture.
- Shift lights.
- Gauges controlled by small scripts. Not planned here; section 6.17 explains why.

---

## 4. Telemetry readers

| Project | Licence | What it reads | Worth adding |
|---|---|---|---|
| [gpmf-parser](https://github.com/gopro/gpmf-parser) (GoPro) | MIT or Apache-2.0 · **Adapt** | GoPro's official format description and parser | The authoritative source for every stream, unit and camera. Its small sample files suit our tests. |
| [gopro-telemetry](https://github.com/JuanIrache/gopro-telemetry) and [gpmf-extract](https://github.com/JuanIrache/gpmf-extract) | MIT · **Adapt** | GoPro, to GPX, KML, GeoJSON, CSV and After Effects data | Filters for precision, fix and wrong speed; smoothing; sea-level correction for older cameras; highlights from the file header; joining recordings |
| [telemetrik](https://github.com/kmatzen/telemetrik) | MIT · **Adapt** | GoPro, without ffmpeg | Two times for each reading: the sensor's clock and the video's |
| [telemetry-parser](https://github.com/AdrianEddy/telemetry-parser) (Gyroflow) | MIT or Apache-2.0 · **Adapt** | GoPro, DJI, Insta360, Sony, Canon, CAMM and many more | The best open source for motion data outside GoPro |
| [ExifTool](https://github.com/exiftool/exiftool) | GPL-3.0 · **Ideas** | 128 kinds of timed GPS data in video files, including many dashcams | Shows which formats exist |
| [dji-drone-metadata-embedder](https://github.com/CallMarcus/dji-drone-metadata-embedder) | MIT · **Adapt** | DJI `.SRT` in all known forms, Autel | A precise description of each DJI text form; removing or blurring positions; checking for time drift |
| [DJI_SRT_Parser](https://github.com/JuanIrache/DJI_SRT_Parser) | MIT · **Adapt** | DJI `.SRT` | A second opinion on the DJI forms |
| [gopro-utils](https://github.com/KonradIT/gopro-utils) | BSD-2 · **Adapt** | GoPro, in Go | Another independent reading of the format |
| [gopro-video-sync](https://github.com/evoth/gopro-video-sync) | MIT · **Adapt** | Two cameras mounted together | Offset from gyroscope and accelerometer, confirmed by sound, and an honest "could not determine" |
| [CoreGPX](https://github.com/vincentneo/CoreGPX) | MIT · **Adapt** | GPX in Swift | How GPX extensions vary in practice |
| [FitFileParser](https://github.com/roznet/FitFileParser), [FitDataProtocol](https://github.com/FitnessKit/FitDataProtocol) | MIT · **Not used** | Garmin FIT in Swift | Must not be opened, because our reader is made in a clean room. See [Implementation.md, 23.3](Implementation.md#233-the-fit-format). |
| [gpx.studio](https://github.com/gpxstudio/gpx.studio) | MIT · **Adapt** | Online GPX editor | Clean-up tools for tracks |

---

## 5. Map and globe projects

Apple's MapKit can show picture tiles from other servers, but it does not draw open vector map data, and we found no permission to use Apple's own maps in exported video ([Implementation.md, 13.1](Implementation.md#131-what-each-map-source-allows)). QuickOverlay therefore needs its own map drawing. These projects show how it is done.

| Project | Licence | Learn from it |
|---|---|---|
| [MapLibre GL JS](https://github.com/maplibre/maplibre-gl-js) | BSD-3 · **Adapt** | The leading open engine for vector maps: styles, line joins, label placement, terrain, globe view |
| [MapLibre Native](https://github.com/maplibre/maplibre-native) | BSD-2 · **Adapt** | The same in C++, with a Metal version |
| [CesiumJS](https://github.com/CesiumGS/cesium) | Apache-2.0 · **Adapt** | Exact positions on a globe without jitter, sky and atmosphere, terrain detail by distance |
| [OpenGlobus](https://github.com/openglobus/openglobus) | Apache-2.0 · **Adapt** | A compact globe with terrain |
| [deck.gl](https://github.com/visgl/deck.gl) | MIT · **Adapt** | Animated trips along a route, many points at once |
| [globe.gl](https://github.com/vasturiano/globe.gl) and three-globe | MIT · **Adapt** | Attractive globe looks: arcs, rings, night side |
| [geo-three](https://github.com/tentone/geo-three) | MIT · **Adapt** | Turning height tiles into terrain |
| [streets-gl](https://github.com/StrandedKitty/streets-gl) | MIT · **Adapt** | Buildings in 3D from OpenStreetMap |
| [Tangram ES](https://github.com/tangrams/tangram-es) | MIT · **Adapt** | Map styles with lighting and materials |
| [earth](https://github.com/cambecc/earth) | MIT · **Adapt** | Globe projections and moving particles, useful for wind |
| [Procedural GL JS](https://github.com/felixpalmer/procedural-gl-js) | MPL-2.0 · **Adapt** | Smooth terrain on modest hardware. Same licence as ours. |
| [harp.gl](https://github.com/heremaps/harp.gl) | Apache-2.0 · **Adapt** | Vector maps on a sphere. No longer developed. |
| [iTowns](https://github.com/iTowns/itowns) | MIT or CeCILL-B · **Adapt** | Terrain from national map services |
| [d3-geo](https://github.com/d3/d3-geo) | ISC-style · **Adapt** | Map projections and cutting shapes at the edge of a globe |
| [GeographicLib](https://github.com/geographiclib/geographiclib-c) | MIT · **Adapt** | Distances and directions on the ellipsoid, correct to a few nanometres anywhere on Earth, with an official test set |
| [earcut](https://github.com/mapbox/earcut) | ISC · **Adapt** | Fast division of areas into triangles |
| [msdfgen](https://github.com/Chlumsky/msdfgen) | MIT · **Adapt** | Text that stays sharp when turned or scaled |

**Open data and formats**

| Source | Terms | Use |
|---|---|---|
| [OpenFreeMap](https://openfreemap.org/tos/) | Free, also commercially; credit required | Online map data for 2D and 3D maps |
| [PMTiles](https://github.com/protomaps/PMTiles) | Open specification | A whole map area in one file that the user can import |
| [Natural Earth](https://www.naturalearthdata.com/about/terms-of-use/) | Public domain | The globe, shipped with the app |
| [Mapterhorn](https://mapterhorn.com/data-access/) | Open data, credit per source | Terrain heights |
| [AWS Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) | Open data, credit per source | Terrain heights, second source |

---

## 6. Catalogue: everything worth adding

The **Plan** column shows the phase in [Todo.md](Todo.md) where the item is built. "Later" means after version 1.0. "No" means not planned, with the reason.

### 6.1 Opening video

| ID | What | Seen in | Plan |
|---|---|---|---|
| O1 | One or several MP4 or MOV files, H.264 and HEVC, 8-bit and 10-bit | All | 4 |
| O2 | Files or folders dropped on the window | CamHUD (files) | 4 |
| O3 | Chapter files joined into one recording with continuous time and telemetry | zoellner, gopro-dashboard-overlay, CamHUD | 4 |
| O4 | Rotated and vertical video | GPStitch, gpx2video | 4 |
| O5 | Non-square pixels and varying frame rate | gpx2video | 4 |
| O6 | HDR video | CamHUD (warning only) | 6 |
| O7 | No video at all: an overlay from data alone | gopro-dashboard-overlay, GPStitch | 6 |
| O8 | Time-lapse, TimeWarp and slow motion | gopro-dashboard-overlay, gpx2video, CamHUD | 8 |
| O9 | A second camera as picture in picture | CamHUD, OpenLap, RaceRender | 10 |
| O10 | A demo project that needs no files | CamHUD, Ride Studio | 15 |
| O11 | The camera's small companion file (LRV) used while editing | Described by GoPro | Later |
| O12 | Items placed correctly inside 360° video | CamHUD | Later |
| O13 | Photos with positions along the route | Ride Studio | Later |

### 6.2 Telemetry inside the video

| ID | What | Seen in | Plan |
|---|---|---|---|
| T1 | GoPro, every stream in [7.1](#71-gopro) | All GoPro readers | 2 |
| T2 | GoPro settings and highlight marks from the file header | gopro-telemetry, gpmf-parser | 2 |
| T3 | Unknown streams kept, shown, and usable in items | Telemetry Overlay, CamHUD | 2, 10 |
| T4 | DJI text telemetry stored as subtitles in the video | CamHUD, ExifTool | 7 |
| T5 | DJI embedded data (`djmd`) in action cameras and drones | GPStitch, telemetry-parser, Drone Path | 14 |
| T6 | Insta360 | telemetry-parser, CamHUD | 14 |
| T7 | CAMM, Google's open format for motion and position | telemetry-parser, CamHUD | 14 |
| T8 | Sony and Canon MP4 | telemetry-parser | 14 |
| T9 | Phones: position and timed metadata in MOV and MP4 | ExifTool | 14 |
| T10 | Dashcams | ExifTool, GPStitch | 14 |
| T11 | RED, Blackmagic and ARRI raw video | telemetry-parser | No: not MPEG-4 video |

### 6.3 Telemetry in separate files

| ID | What | Seen in | Plan |
|---|---|---|---|
| S1 | GPX 1.0 and 1.1, with heart rate, cadence, power and temperature extensions | Most | 7 |
| S2 | TCX | Cyclemetry, gpx2video, CamHUD | 7 |
| S3 | KML and KMZ, including timed tracks | CamHUD | 7 |
| S4 | GeoJSON | gopro-telemetry (writes) | 7 |
| S5 | CSV and TSV, with columns and units recognised | CamHUD, OVRLEY | 7 |
| S6 | NMEA 0183 from GPS and boat instruments | CamHUD | 7 |
| S7 | IGC from gliders and paragliders | CamHUD, OVRLEY | 7 |
| S8 | VBO from track loggers | CamHUD, OVRLEY, OpenLap | 7 |
| S9 | DJI `.SRT` files, all known forms | GPStitch, dji-drone-metadata-embedder | 7 |
| S10 | Any supported video used only for its data | — | 7 |
| S11 | FIT from sports watches and bike computers | Most | 7 |
| S12 | Dive logs: UDDF and Subsurface | OVRLEY | 14 |
| S13 | Autel subtitle files | dji-drone-metadata-embedder | 14 |
| S14 | Apple Health export | Ride Studio | Later |
| S15 | Drone flight logs: ArduPilot, Betaflight | telemetry-parser | Later |
| S16 | MoTeC and AiM binary logs | OpenLap | Later: both can export CSV |
| S17 | Direct download from sports services | CamHUD (one service) | No: needs accounts and sends data out |

### 6.4 Cleaning and calculated values

| ID | What | Seen in | Plan |
|---|---|---|---|
| C1 | Values calculated between readings; long gaps shown as missing, never invented | GPStitch | 1 |
| C2 | Filters for fix, DOP, impossible speed and area | gopro-dashboard-overlay, gopro-telemetry, CamHUD | 9 |
| C3 | Smoothing that does not delay the value | gopro-telemetry, CamHUD | 9 |
| C4 | GPS quality report with a grade and plain advice | GPStitch | 9 |
| C5 | Sea-level altitude for GoPro cameras before HERO8 | gopro-telemetry | 9 |
| C6 | Sensor axes changed for sideways or upside-down mounting | CamHUD | 9 |
| C7 | Speed, distance, course, slope, vertical speed, gain and loss | gopro-dashboard-overlay, CamHUD | 9 |
| C8 | Acceleration and G-force from GPS, and lean angle from turning | CamHUD | 9 |
| C9 | Pace, averages, highest values, moving time | gpx2video, CamHUD | 9 |
| C10 | Distance and direction to the start | CamHUD | 9 |
| C11 | Heart rate and power zones, power for body weight | OVRLEY, CamHUD | 9 |
| C12 | A steady number that does not flicker between two values | Drone Path | 9 |
| C13 | Altitude replaced by terrain height | — | 12 |
| C14 | Time in the air during jumps | — | Later |

### 6.5 Matching time

| ID | What | Seen in | Plan |
|---|---|---|---|
| Y1 | By clock: GPS time against the video's date | GPStitch, OVRLEY, CamHUD | 8 |
| Y2 | By comparing speed curves | CamHUD | 8 |
| Y3 | By comparing other signals: turning, G-force, altitude, engine speed | OpenLap, gopro-video-sync | 8 |
| Y4 | Two cameras by motion sensors, confirmed by sound | gopro-video-sync, OpenLap | 8 |
| Y5 | Wrong time zones found and repaired | GPStitch | 8 |
| Y6 | A confidence for each result, and no guess when it is unclear | CamHUD, gopro-video-sync, OpenLap | 8 |
| Y7 | By hand: drag the curve, match a moment, line up start or end, one frame at a time | CamHUD | 8 |
| Y8 | Clock drift and changed speed, using two matched moments | CamHUD (one speed) | 8 |
| Y9 | Data that starts before or after the video | OVRLEY | 8 |
| Y10 | Movement in the picture compared with G-force | OpenLap | Later |

### 6.6 Timecode

| ID | What | Seen in | Plan |
|---|---|---|---|
| K1 | Read the camera's timecode, including drop-frame | GPStitch (keeps it) | 8 |
| K2 | Set, shift or restart timecode | — | 8 |
| K3 | Create timecode from GPS time, the file date, a typed value or another clip | — | 8 |
| K4 | Continuous timecode across chapter files | — | 8 |
| K5 | Save new timecode to a copy without re-encoding the video | — | 8 |
| K6 | Write timecode into every export, so that editing programs can link the new file to the original | CamHUD, GPStitch | 8 |
| K7 | Show timecode as an overlay item | CamHUD | 10 |

### 6.7 Several sources at once

| ID | What | Seen in | Plan |
|---|---|---|---|
| M1 | Each item chooses its source | CamHUD | 13 |
| M2 | One map with several dots, routes, names and colours | — | 13 |
| M3 | One chart or gauge with several sources | OVRLEY (several values) | 13 |
| M4 | Fill gaps in one source from another | gopro-dashboard-overlay | 13 |
| M5 | Prefer one source over another, for each measurement | gopro-dashboard-overlay | 13 |
| M6 | Merge positions statistically, weighted by GPS quality | — | 13 |
| M7 | A warning when two sources clearly followed different routes | — | 13 |
| M8 | Distance and time gap between two sources | — | 13 |

### 6.8 Overlay items by class

Each class becomes one field in the library, and each item one subfield that can be clicked or dragged. All are built in phase 10 unless another phase is given.

| Class | Items | Seen in |
|---|---|---|
| **Speed** | Speed, 3D speed, pace, average, highest so far, zero-to-speed timer | gopro-dashboard-overlay, gpx2video, CamHUD |
| **Distance** | Distance, remaining distance, progress along the route, distance to start, distance timer | gopro-dashboard-overlay, CamHUD |
| **Height** | Altitude, height above start, gain, loss, vertical speed, slope, height profile | gopro-dashboard-overlay, CamHUD, GPS Overlay on Video |
| **Position** | Coordinates, fix, satellites, DOP, accuracy, signal quality light | CamHUD |
| **Direction** | Compass rose, compass tape, arrow, course against heading, direction to start | gopro-dashboard-overlay, CamHUD |
| **Motion** | G-meter with trail, G per axis, total G, lean, pitch, roll, rotation speed, horizon, camera orientation in 3D | CamHUD, OpenLap, FlightTrace |
| **Maps** | Following map, whole route, route outline without map (11), 3D map, globe (12) | gopro-dashboard-overlay, Telemetry Overlay, Drone Path |
| **Time** | Clock, date, elapsed time, stopwatch, countdown, timecode | gopro-dashboard-overlay, CamHUD |
| **Body** | Heart rate, heart rate zones, cadence, power, power zones, power for weight, temperature, breathing | gopro-dashboard-overlay, OVRLEY, CamHUD |
| **Vehicle** | Engine speed, gear, bike gears, throttle, brake, steering, shift light, oil, coolant, fuel, battery | CamHUD, OpenLap, RaceRender |
| **Aircraft and drone** | Airspeed, altimeter, attitude, head-up horizon, heading indicator, turn coordinator, vertical speed, gimbal, control sticks, home distance | CamHUD, FlightTrace, Telemetry Overlay |
| **Water and wind** | Depth, dive profile, decompression ceiling, water temperature, wind, course and speed made good | OVRLEY, CamHUD, Telemetry Overlay |
| **Camera** | ISO, shutter, aperture, exposure correction, white balance, focal length, sound level, detected scene, faces | GPStitch, CamHUD, gpmf-parser |
| **Laps** | Lap time, last, best, live difference, lap list, sectors, corner speeds, splits, lap map, scoreboard | OpenLap, OVRLEY, CamHUD |
| **Charts** | Value over time, value over distance, up to five values, short trace, time in zones | OVRLEY, gopro-dashboard-overlay, CamHUD |
| **Text and pictures** | Title, text with live values, picture, logo, panel, shape, video in picture, pictures moved by data | CamHUD, OpenLap |
| **Custom** | Any stream or column the app does not know | Telemetry Overlay, CamHUD |

### 6.9 Gauge styles

Any single measurement can use any suitable style. G1, G2, G3 and G7 are built in phase 3, the rest in phase 10.

| ID | Style | Seen in |
|---|---|---|
| G1 | Digits with unit, label and icon | All |
| G2 | Dial with needle | gopro-dashboard-overlay, CamHUD |
| G3 | Bar | gopro-dashboard-overlay |
| G4 | Arc and ring | gopro-dashboard-overlay, CamHUD, OVRLEY |
| G5 | Segments | OVRLEY |
| G6 | Bar with zones | gopro-dashboard-overlay |
| G7 | Bar with a middle zero, for plus and minus | CamHUD |
| G8 | Moving tape, as in an aircraft | CamHUD, Telemetry Overlay |
| G9 | Marker that runs along an arc | gopro-dashboard-overlay |
| G10 | Corner gauge | OVRLEY |
| G11 | Tilt and protractor | CamHUD |
| G12 | Short trace, like an oscilloscope | CamHUD, Telemetry Overlay |
| G13 | Chart over time or distance | gopro-dashboard-overlay, CamHUD, OVRLEY |
| G14 | Lamp: on or off | CamHUD |
| G15 | Colour tile that follows the value | CamHUD |
| G16 | Statistics: lowest, highest, average | CamHUD |
| G17 | The user's own picture, turned, scaled, moved or revealed | CamHUD |

### 6.10 Appearance and movement

| ID | What | Seen in | Plan |
|---|---|---|---|
| L1 | Matching design families, so items on screen belong together | Ride Studio, OpenLap | 10 |
| L2 | Colours for the project, with exceptions for one item | CamHUD | 10 |
| L3 | Colour that follows the value, and a warning level | CamHUD | 10 |
| L4 | Any installed font, shown in its own look | GPStitch | 5 |
| L5 | Digits of equal width, so numbers do not jump sideways | — | 3 |
| L6 | Outline, shadow, panel, blurred background, gradient, opacity | CamHUD, OVRLEY, gopro-dashboard-overlay | 10 |
| L7 | Fade in, fade out, and showing an item only part of the time | CamHUD, Telemetry Overlay | 10 |
| L8 | Drawn at the video's own frame rate with motion finer than a pixel | GPStitch | 3 |
| L9 | A choice for missing data: hide, show a dash, or keep the last value for a while | CamHUD | 10 |
| L10 | Sensible ranges and tick marks chosen from the data, changeable by hand | CamHUD | 10 |
| L11 | Numbers that change only as often as people can read them, or more slowly on purpose, for a stepped look | CamHUD, your wish | 5 |
| L12 | A choice of accent colour, and of dark or light panels | Your wish | 5 |
| L13 | Variants that look like real instruments, with metal, glass and printed scales (skeuomorphic) | Your wish | 10 |

### 6.11 Placement

| ID | What | Seen in | Plan |
|---|---|---|---|
| P1 | Drag from the library to the picture | GPS Overlay on Video, GPStitch | 5 |
| P2 | Click to add, without dragging | CamHUD | 5 |
| P3 | Free placement | All editors | 5 |
| P4 | Grid with a chosen number of columns and rows | GPStitch, OVRLEY (snap to a fixed step) | 5 |
| P5 | Nine set positions: corners, edges and middle, with items stacked neatly | CamHUD (corner buttons), Cyclemetry (anchor points) | 5 |
| P6 | Snapping to the middle, margins and other items, with a key to switch it off | CamHUD, OpenLap, OVRLEY, FlightTrace | 5 |
| P7 | Resize, rotate, lock, hide, group, order, duplicate, align, distribute | CamHUD, FlightTrace | 5 |
| P8 | Arrow keys for small steps | CamHUD, OpenLap | 5 |
| P9 | Guides for thirds and safe areas | CamHUD | 5 |
| P10 | A layout that adapts when the picture changes from wide to vertical | — | 5 |
| P11 | Undo and redo for everything | CamHUD, OVRLEY, OpenLap | 5 |

### 6.12 Maps in 2D

| ID | What | Seen in | Plan |
|---|---|---|---|
| N1 | Route outline without a map | gopro-dashboard-overlay | 11 |
| N2 | Map that follows the position | gopro-dashboard-overlay, CamHUD | 11 |
| N3 | Whole route at once | gopro-dashboard-overlay | 11 |
| N4 | North up or direction of travel up | gopro-dashboard-overlay | 11 |
| N5 | Travelled and remaining route drawn differently | CamHUD | 11 |
| N6 | Route coloured by speed, altitude, heart rate or another value | Telemetry Overlay, CamHUD | 11 |
| N7 | Several styles made from the same data: light, dark, outdoor, minimal, high contrast | gopro-dashboard-overlay (about 30) | 11 |
| N8 | Rectangle, rounded or round, opacity, faded edges | gopro-dashboard-overlay | 11 |
| N9 | Zoom that follows the speed | — | 11 |
| N10 | Labels that stay upright and do not collide | MapLibre | 11 |
| N11 | Finish line and sectors on the map | OpenLap | 11 |
| N12 | Imported map files for use without internet | — | 11 |
| N13 | The user's own map server | CamHUD | 11 |
| N14 | Map credit drawn into the exported picture automatically | Drone Path | 11 |

### 6.13 Maps in 3D and globe

| ID | What | Seen in | Plan |
|---|---|---|---|
| Q1 | Terrain with adjustable strength and light | Telemetry Overlay, Drone Path (replay), MapLibre | 12 |
| Q2 | Camera that follows, circles or stands still, moving smoothly | Drone Path (follow and overview) | 12 |
| Q3 | Route as a line on the ground, or a ribbon at the real height | Drone Path, CesiumJS | 12 |
| Q4 | Buildings in 3D | Drone Path (replay), streets-gl, Tangram ES | 12 |
| Q5 | Globe with land, borders, day and night, and atmosphere | globe.gl, CesiumJS | 12 |
| Q6 | A flight from the globe down to the start of the route | — | 12 |
| Q7 | Light from the sun's true position at that time and place | CesiumJS | 12 |
| Q8 | Satellite pictures | Drone Path | Later: needs a source whose terms allow it |

### 6.14 Preview and playback

| ID | What | Seen in | Plan |
|---|---|---|---|
| V1 | Preview and export drawn by the same code | OVRLEY, CamHUD, OpenLap | 3, 4 |
| V2 | Values that match the shown frame exactly | — | 4 |
| V3 | Play, pause, one frame at a time, faster and slower, J K L keys | CamHUD, OVRLEY | 4 |
| V4 | Full screen playback with the overlay, without making a file | — | 5 |
| V5 | A second window for another display | CamHUD | 5 |
| V6 | Overlay alone on a checked background | — | 5 |
| V7 | In and out points, and a loop between them | CamHUD, OVRLEY | 5 |
| V8 | Save the shown frame as a picture | CamHUD | 6 |

### 6.15 Export

| ID | What | Seen in | Plan |
|---|---|---|---|
| E1 | Transparent ProRes 4444 | CamHUD, Cyclemetry, OVRLEY | 6 |
| E2 | Transparent HEVC, much smaller | CamHUD | 6 |
| E3 | Green, blue or black background | CamHUD, Telemetry Overlay | 6 |
| E4 | Transparent picture sequence | CamHUD | 6 |
| E5 | Burned in: HEVC, H.264 or ProRes | All | 6 |
| E6 | Overlay kept separate from the video | — | 6 |
| E7 | Sound copied unchanged | GPStitch, CamHUD | 6 |
| E8 | Queue that runs while editing continues | CamHUD, Telemetry Overlay | 6 |
| E9 | Export that can be continued after an interruption | — | 6 |
| E10 | Part of the video, one lap, or one file per lap | OpenLap, CamHUD | 6, 9 |
| E11 | Date, place and camera details kept in the new file | GPStitch | 6 |
| E12 | The camera's telemetry track kept in the new file | — | 14 |
| E13 | GPX, KML, KMZ, GeoJSON, CSV and TCX | juanmcasillas, gopro-telemetry, Drone Path | 7 |
| E14 | Values as subtitles the viewer can switch on and off | — | 7 |
| E15 | Points on export thinned to a chosen rate | zoellner, gopro-telemetry | 7 |
| E16 | Data for After Effects (`mgjson`) | gopro-telemetry | Later |
| E17 | Markers for editing programs | Drone Path | Later |

### 6.16 Templates and many files

| ID | What | Seen in | Plan |
|---|---|---|---|
| B1 | Ready templates for cycling, running, driving, flying, sailing and more | CamHUD, Cyclemetry | 15 |
| B2 | Save, share and import templates | GPStitch, Telemetry Overlay | 15 |
| B3 | Preview of a template with the user's own data | CamHUD | 15 |
| B4 | One layout applied to many videos | GPStitch, CamHUD | 15 |
| B5 | One data file shared by many clips, each at the right distance | GPStitch | 15 |
| B6 | Quick start: choose video, choose template, export | GPStitch | 15 |

### 6.17 Privacy, interface and help

| ID | What | Seen in | Plan |
|---|---|---|---|
| H1 | Privacy zones that hide chosen places in every item and export | gopro-dashboard-overlay | 9 |
| H2 | Start and end of a route hidden within a radius | Drone Path | 9 |
| H3 | Everything stays on the Mac; map requests only after permission | OVRLEY, CamHUD | 11 |
| H4 | Library shows which items the user's data can fill | CamHUD, OVRLEY | 5 |
| H5 | Only relevant settings shown | CamHUD | 5 |
| H6 | Short help for common problems | CamHUD | 15 |
| H7 | Route on a map beside the video while syncing | GPS Overlay on Video | 8 |
| H8 | Library of all recordings, searched by place | Drone Path | Later |
| H9 | Scripted gauges | RaceRender | No: hard to keep safe, and "text with live values" covers most needs |
| H10 | Command line version | gopro-dashboard-overlay, CamHUD | Later: the app is asked to be graphical |

---

## 7. What is recorded inside the files

### 7.1 GoPro

Telemetry sits in its own track (`gpmd`) in the format GPMF. Source: [gpmf-parser](https://github.com/gopro/gpmf-parser). Rates are approximate and drift, so times must be measured, not assumed.

| Code | Meaning | Rate per second | Cameras |
|---|---|---|---|
| `ACCL` | Acceleration, 3 axes, m/s² | 200 | HERO5 and later. Axis order differs between models. |
| `GYRO` | Rotation, 3 axes, rad/s | 200 to 400, Fusion 3200 | HERO5 and later |
| `MAGN` | Compass sensor, µT | 24 | Fusion, MAX, MAX2 |
| `GPS5` | Latitude, longitude, altitude, 2D and 3D speed | 18, or 10 on HERO11 | HERO5 to HERO11, Fusion, MAX |
| `GPSU`, `GPSF`, `GPSP` | GPS time, fix, DOP × 100 | 1 | With `GPS5` |
| `GPS9` | As `GPS5`, plus date, time, DOP and fix for every point | 10 | HERO11, HERO13, MAX2, MISSION 1 |
| `CORI`, `IORI` | Camera and picture orientation | Frame rate | HERO8 and later, MAX |
| `GRAV` | Direction of gravity | Frame rate | HERO8 and later, MAX |
| `MNOR`, `OCNF` | Magnetic north and its confidence | Frame rate | MAX2 |
| `SHUT`, `ISOE`, `ISOG` | Exposure time, ISO, sensor gain | Frame rate | HERO5 and later |
| `WBAL`, `WRGB` | White balance, colour gains | Frame rate | HERO6 and later |
| `FACE`, `FCNM` | Faces, and their number | 8 to 30 | HERO6 and later; the content varies by model |
| `YAVG`, `HUES`, `UNIF`, `SCEN` | Brightness, colours, evenness, type of scene | 8 to 10 | HERO7 and later |
| `AALP`, `WNDM`, `MWET` | Sound level, wind filter, wet microphone | 10 | HERO8 and later |
| `MSKP`, `LSKP` | Skipped frames in the main and small video | Frame rate | HERO9 and later |
| `TMPC` | Sensor temperature | With its stream | Several |
| `DISP` | Depth, in 360° modes | Frame rate | MAX |

**No GPS receiver:** for example HERO10 Black Bones and HERO12. The receiver is back in HERO13. These cameras still record motion, and a separate GPX file can supply the position.

**File header.** Camera model, firmware, lens and lens distortion, field of view, stabilisation, frame rate, resolution, Protune settings, time zone, recording identifier and highlight marks.

### 7.2 DJI

| Where | Models | Contents |
|---|---|---|
| `.SRT`, values in square brackets | Mini 3 Pro, Mini 4 Pro | Position, height above start and sea level, ISO, shutter, aperture |
| `.SRT`, longer form with date and frame count | Mavic 3, Air 2S | Also exposure correction, colour temperature, focal length |
| `.SRT`, newer long form with real decimals | Mini 5 Pro, Air 3S, Mavic 4 Pro, Neo 2, Avata 360 | As above. Aperture is written as 1.8, not 180. |
| `.SRT`, `GPS(...)` and `HOME(...)` | Mavic Pro, Phantom 4 | Position, start position, distance, height |
| `.SRT`, one compact line | Phantom 4 RTK | Also horizontal and vertical speed, aircraft and gimbal angles |
| `djmd` data track | Osmo Action 4, 5 and 6, newer drones | Position, motion and camera data in a binary form that differs by model |

### 7.3 Other cameras

| Family | Where the data is | Notes |
|---|---|---|
| Insta360 | After the end of the video in `.insv` and some `.mp4` files | Motion, exposure, GPS from a phone, watch or remote |
| Sony, Canon | Data track in the video | Motion, lens and exposure |
| CAMM | Data track `camm` | Google's published format, used by 360° and some Android cameras |
| iPhone and Android | One position in the file header, sometimes timed data | Position for the whole clip |
| Dashcams: Novatek-based (Viofo and many others), BlackVue, Nextbase, Garmin, Kenwood, Vantrue, 70mai, Thinkware | Blocks or boxes that differ by brand | Position and speed, sometimes motion. Some are scrambled. |
| Drones by Autel, Yuneec | Subtitles or side files | Autel writes longitude before latitude |

---

## 8. Lessons from the other projects

- **Draw the preview and the export with the same code.** CamHUD, OVRLEY and OpenLap all do, and each names it as a main advantage.
- **Store standard units and convert only for display.** CamHUD does this, and it avoids a whole class of errors.
- **Never trust the stated rate of a sensor.** GoPro's own notes show 200 readings a second measured as 201.9.
- **Never trust the clock's time zone.** GPStitch needs three strategies to repair it.
- **Say "I don't know" instead of guessing.** Sync that is confidently wrong is worse than sync that asks.
- **Expect damaged and unknown data.** New cameras add new names every year.
- **Never put real recordings in the project.** They show where people live.
- **Test with real camera files.** CamHUD says openly that made-up files prove the arithmetic, not the cameras.

---

## 9. What QuickOverlay can do better

None of the open projects above was found to do these:

1. **Merge several GPS receivers into one better track**, using signal quality.
2. **Create and repair timecode**, and save it without re-encoding the video.
3. **Offer a 2D map, 3D terrain and a globe as overlay items in the exported video**, drawn from data whose terms allow it. Drone Path comes closest: it exports 2D maps and shows 3D terrain on screen.
4. **Continue an interrupted export** where it stopped.
5. **Offer free, grid and set positions together**, with a layout that adapts when the picture changes from wide to vertical.

For the rest, CamHUD shows how much one native Mac app can do without extra programs. It is the one to measure against.
