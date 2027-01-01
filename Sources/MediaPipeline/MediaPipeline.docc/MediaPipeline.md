# ``MediaPipeline``

Playback and export of video with an overlay.

## Overview

This module moves video frames from the file, through the drawing, to the screen or to a new file. It decides when a frame is drawn. It does not decide what is drawn.

| Subject | Start with |
|---|---|
| Playback | ``PlayableRecording``, ``PreviewPlayer`` |
| The picture that is seen | ``PlayerPictures``, ``ShownPicture`` |
| Drawing onto the screen | ``PreviewScreen`` |
| Errors | ``PlaybackError`` |

Inside the module, `PictureReceiver` gets every picture that macOS has decoded. AVFoundation creates it, and `NumberedPictures` tells it what it must know. `PictureRecognition` finds out which picture of the recording it is, and notices if it is a wrong or an old one. Then it waits in a `PictureQueue` until it is due. `PicturePace` decides if a picture that is a little late is still seen, and `ScreenRhythm` tells it how fast the screen is. So every value that is shown can be taken from the exact time of the picture.

If pictures stay away, a `DiskInquiry` finds out if the disk is to blame, because Apple's player does not tell.

A `ScreenThread` draws, and does not depend on the interface. `ScreenPainter` does the work each time the screen can show something new. The interface leaves its wishes in a `ScreenMailbox`. While nothing changes, the thread rests until the `Bell` rings.

**May import:** all modules except OverlayInterface.
