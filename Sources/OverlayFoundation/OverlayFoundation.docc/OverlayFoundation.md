# ``OverlayFoundation``

Time, units, positions and statistics that all other modules build on.

## Overview

This module answers questions such as how far it is between two places, or what a speed is in knots. It knows nothing about video files, cameras or drawing.

| Subject | Start with |
|---|---|
| Time | ``TimePoint``, ``VideoTime``, ``SourceTime``, ``ClockTime``, ``StatedTime``, ``FrameRate`` |
| Units | ``Quantity``, ``MeasurementUnit``, ``ValueFormatter`` |
| Positions | ``Coordinate``, ``Geodesic``, ``Direction``, ``Orientation`` |
| Recorded values | ``SampleSeries``, ``SampleTimes``, ``Interpolatable``, ``Envelope`` |
| Statistics | ``Distribution`` |
| Errors | ``ExplainedError``, ``ErrorExplanation``, ``FileError``, ``WebError`` |
| Content of files | ``ByteView``, ``FourCharacterCode`` |
| Values that are used again and again | ``RecentValues`` |
| Files that the user has chosen | ``FileSearch``, ``FileAccess``, ``FileBookmark`` |
| Many open files | ``OpenFileLimit`` |
| Disks that the user ejects | ``Disk``, ``EjectionWatcher`` |
| A display that stays awake | ``AwakeDisplay`` |
| Files, internet and time of day | ``ReadableFile``, ``DiskFile``, ``WebClient``, ``HTTPSClient``, ``WallClock``, ``SystemClock`` |

**May import:** nothing. It is the bottom of the project.
