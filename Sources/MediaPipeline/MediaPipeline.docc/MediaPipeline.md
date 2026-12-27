# ``MediaPipeline``

Playback and export of video with an overlay.

## Overview

This module moves video frames from the file, through the drawing, to the screen or to a new file. It decides when a frame is drawn. It does not decide what is drawn.

| Subject | Start with |
|---|---|
| Playback | ``PlayableRecording``, ``PreviewPlayer`` |
| The picture that is seen | ``PlayerPictures``, ``ShownPicture`` |
| Errors | ``PlaybackError`` |

Inside the module, `PictureReceiver` gets every picture that macOS has decoded. AVFoundation creates it, and `NumberedPictures` tells it what it must know. `PictureRecognition` finds out which picture of the recording it is, and notices if it is a wrong or an old one. Then it waits in a `PictureQueue` until it is due. So every value that is shown can be taken from the exact time of the picture.

**May import:** all modules except OverlayInterface.
