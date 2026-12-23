# ``OverlayFoundation``

Time, units, positions and statistics that all other modules build on.

## Overview

This module answers questions such as how far it is between two places, or what a speed is in knots. It knows nothing about video files, cameras or drawing.

| Subject | Start with |
|---|---|
| Time | ``TimePoint``, ``VideoTime``, ``SourceTime``, ``ClockTime`` |
| Units | ``Quantity``, ``MeasurementUnit``, ``ValueFormatter`` |
| Positions | ``Coordinate``, ``Geodesic``, ``Direction``, ``Orientation`` |
| Recorded values | ``SampleSeries``, ``SampleTimes``, ``Interpolatable``, ``Envelope`` |
| Statistics | ``Distribution`` |

**May import:** nothing. It is the bottom of the project.
