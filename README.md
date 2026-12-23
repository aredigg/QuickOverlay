# QuickOverlay

QuickOverlay is a Mac app that puts speed, maps, heart rate and other live data on top of your videos from GoPro and similar cameras.

> **QuickOverlay is being developed and cannot be used yet.** This page describes how the finished app is meant to work. See the [plan](Implementation.md) and the [work list](Todo.md).

## What it does

- **Reads the data in your video.** Position, speed, altitude, motion, camera settings and more.
- **Reads other files too.** GPX and similar files from a watch, phone or bike computer, or the data from another video.
- **Matches data and video in time**, automatically or by hand. It can also change or recreate the video's timecode.
- **Shows it well.** Gauges, text, charts, 2D maps, 3D maps and a globe.
- **Handles several sources.** Show them side by side, together on one map, or merged into one more accurate track.
- **Plays the result at once**, without making a file.
- **Exports** a transparent overlay for your editing program, or a finished video. Your original video is never changed.
- **Saves the data** as GPX, KML, CSV and other formats.

Everything happens on your Mac. The internet is used only for maps, and only after you have said yes.

## Install

### What you need

- A Mac with macOS 27 or newer

### Download

There is no download yet. It will be described here when the first version is released.

### Build it yourself

You can build the app already, but it only shows an empty window so far. You also need Xcode 27 or newer. A developer account is not needed.

1. Install Apple's Metal Toolchain. You only need to do this once:

   ```sh
   xcodebuild -downloadComponent MetalToolchain
   ```

2. Download the project:

   ```sh
   git clone --branch development https://github.com/aredigg/QuickOverlay.git
   ```

3. Open `QuickOverlay.xcodeproj` in Xcode.
4. Select the **QuickOverlay** scheme and choose **Product > Run**.

No other programs or packages are needed.

## Use

### 1. Add your video

Drag one or more videos to the window, or choose **File > Add Media**. Parts of the same GoPro recording are joined automatically.

Below the video you see three fields:

| Field | Shows |
|---|---|
| **Metadata** | Camera, settings and what data was found |
| **GPS summary** | Signal quality, distance, highest speed and a small map |
| **Current values** | All values for the picture you are looking at |

### 2. Add more data, if you need it

Drag a GPX file or similar to the window. QuickOverlay matches it to the video and shows how certain it is. If the match is not right, drag the data on the timeline, or choose a moment you recognise in both.

Some cameras have no GPS, for example GoPro HERO12. Add a file from a watch or phone to get speed and maps.

### 3. Add items

The library on the left has one field for each type of item, such as Speed, Maps or Body. Open a field and drag an item to the video, or double-click it.

Choose how items are placed:

- **Free:** anywhere you like, with helpful guides
- **Grid:** in even rows and columns
- **Positions:** corners, edges or centre

Select an item to change its size, colours, font and units in the panel on the right.

### 4. Watch the result

Press Space to play. Choose **View > Enter Full Screen** to see the video with its overlay on the whole screen, without making a file.

### 5. Export

Choose **File > Export**.

| If you want | Choose |
|---|---|
| To use the overlay in an editing program | **Transparent overlay** |
| A finished video to share | **Burn into video** |
| The original video together with an overlay that is kept separate | **Separate** |
| The route or the values as a file | **Data** |

You can keep working while the export runs.

**Before you share:** a map or coordinates can show where you live. Use a privacy zone to hide chosen places.

### Keys

| Key | Does |
|---|---|
| Space | Play or pause |
| J, K, L | Play backwards, stop, play forwards |
| Left, Right | One frame back or forward, when no item is selected |
| I, O | Start and end of the part to export |
| Arrow keys | Move the selected item |
| Command Z | Undo |

---

©️ 2026 Are Digranes
