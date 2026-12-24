# ``MovieContainer``

The structure of MP4 and MOV files.

## Overview

This module finds tracks, samples, timing, timecode and file details, and it can change the timecode in a copy of a file. It does not know what telemetry means, and it never changes an original video.

| Subject | Start with |
|---|---|
| Opening a video | ``MovieFile``, ``MovieError`` |
| Everything in the file | ``OuterBox``, ``Box`` |

**May import:** OverlayFoundation.
