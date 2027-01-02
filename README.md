# QuickOverlay

QuickOverlay is a Mac app that puts speed, maps, heart rate and other live data on top of your videos from GoPro and similar cameras.

> **QuickOverlay is a pre-release, and cannot make a video yet.** So far, it opens and joins videos, saves projects, plays the videos, and shows the speed from a GoPro on a dial. This page describes how the finished app is meant to work. See the [plan](Implementation.md) and the [work list](Todo.md).
>
> The app is built in phases. The branch `production`, which GitHub shows first, is updated each time a phase is finished and checked.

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

Are you a developer? Then see [CONTRIBUTING.md](CONTRIBUTING.md).

## Use

### 1. Add your video

Drag one or more videos, or a folder with videos, to the window, or choose **File > Add Videos**. Parts of the same GoPro recording are joined automatically.

Drag the videos in the list to change their order. To join or split videos yourself, select them and use the **Edit** menu. Removing a video from the list does not delete its file.

Beside the video you see three fields:

| Field | Shows |
|---|---|
| **Video** | Camera, settings and what data was found |
| **GPS** | Signal quality, distance, highest speed and, if you agree, a small map from Apple |
| **Now** | All values for the picture you are looking at |

Close the fields that you do not need, or hide them all with **View > Hide Information**. The list can be hidden in the same menu.

### 2. Add more data, if you need it

Drag a GPX file or similar to the window. QuickOverlay matches it to the video and shows how certain it is. If the match is not right, drag the data on the timeline, or choose a moment you recognise in both.

Some cameras have no GPS, for example GoPro HERO12. Add a file from a watch or phone to get speed and maps.

### 3. Add items

The library on the left has one field for each type of item, such as Speed, Maps or Body. Open a field and drag an item to the video, or double-click it. Pale items have no values in the video that you see.

Choose in the toolbar or in the **Arrange** menu how items are placed. This only matters for the next item that you add or move, so nothing jumps:

- **Free:** anywhere you like. An item that comes close to the middle, an edge or another item is pulled there. Hold Command while you drag to switch this off
- **Grid:** in even rows and columns. An item fills the nearest cells, so its size can change a little
- **Positions:** corners, edges or centre. Several items at the same position are stacked with even spacing, in the order in which you drop them

Click an item to select it. With Shift or Command, you can select several. The commands for them are in the **Arrange** menu, and also open with a right-click:

- **Duplicate** or remove them (⌘D and ⌫)
- **Bring them to the front** or send them to the back, if they cover each other
- **Lock** them, so that you do not move them by mistake
- **Hide** them. **Show All Items** brings them back

Use the arrow keys to move a selected item exactly, and hold Shift for larger steps. Press Esc when you are done. The arrow keys then go through the pictures of the video again.

The timeline below the video shows a curve of the speed, so you find the fast parts and the stops at once. Click it to go there. Zoom with two fingers, or with ⌘+ and ⌘−. ⇧⌘T hides it.

If you only want a part of the video, go to where it should begin and press I, then to where it should end and press O. You can also drag the two handles on the timeline. Press ⌥X to choose the whole video again. With ⇧⌘L, the part is played again and again.

⇧⌘O hides the video, so that you see only the items on gray squares. This is what a transparent overlay will contain.

To see only the video with its items, choose **Show Video in Full Screen** (⌥⌘F) in the **View** menu. Esc brings you back. If you have a second display, **Open Video Window** (⌥⌘V) shows the video there, and you can go on working in the project. Move the mouse over the video to see the buttons for playing.

When an item is selected, its settings are in the panel on the right: style, size, unit, name, font and scale. If several are selected, all of them change together. The list of fonts shows each one in its own look. Colours follow in a later version.

### 4. Watch the result

Press Space to play. A video stops at its end. To play another one, select it in the list. Each video stays where you left it, also when you open the project again.

Choose **View > Enter Full Screen** to see the video with its overlay on the whole screen, without making a file.

### 5. Save your project

QuickOverlay saves every change by itself. Choose **File > Save** once to give the project a name and a place, and **File > Revert To** to go back to an earlier version.

A project does not contain your videos. It remembers where they are, and finds them again if you rename or move them. This also means that a project shows others the names of your folders.

If a video is missing, connect its disk. If you have copied it to another place, click **Locate…** beside it, and choose the folder. QuickOverlay finds all missing videos in it at once, even if they have other names now. You can eject a disk at any time: QuickOverlay closes its videos, and opens them again when the disk is back.

### 6. Export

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
| J, K, L | Play backwards, stop, play forwards. Press J or L again to go twice as fast |
| Left, Right | One frame back or forward, when no item is selected. Hold the key to go on |
| Home, End | First or last frame |
| I, O | Start and end of the part to export |
| Option X | Forget both |
| Shift Command L | Play the part again and again |
| Shift Command O | Show only the items, or the video again |
| Option Command F | Show only the video, in full screen |
| Option Command V | Open or close the window of the video |
| Arrow keys | Move the selected item |
| Control Command S | Hide or show the list |
| Option Command I | Hide or show the information |
| Command ; | Show or hide the guides |
| Command Z | Undo |

---

©️ 2026 Are Digranes
