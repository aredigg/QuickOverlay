# ``MovieContainer``

The structure of MP4 and MOV files.

## Overview

This module finds tracks, samples, timing, timecode and file details, and it can change the timecode in a copy of a file. It does not know what telemetry means, and it never changes an original video.

| Subject | Start with |
|---|---|
| Opening a video | ``MovieFile``, ``MovieError`` |
| Pictures, sound and telemetry | ``MovieTrack``, ``MovieSample`` |
| When something is shown | ``PictureTimes``, ``TrackSegment``, ``TrackTime`` |
| Size, shape and frame rate | ``PictureFormat``, ``PictureFraming`` |
| Date, camera and place | ``MovieDetails`` |
| Telling videos apart | ``MovieIdentity`` |
| Everything else in the file | ``OuterBox``, ``Box`` |

**May import:** OverlayFoundation.
