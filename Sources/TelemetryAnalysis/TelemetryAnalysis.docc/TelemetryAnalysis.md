# ``TelemetryAnalysis``

Values that are cleaned, calculated, matched in time or merged.

## Overview

This module turns recorded telemetry into better or new telemetry: filtered positions, slope, laps, matched clocks and merged GPS tracks. It never changes the recorded values. It returns new ones.

| Subject | Start with |
|---|---|
| A whole ride in a few numbers | ``RouteSummary``, ``PositionGrade`` |
| Mistakes of a receiver | ``CrediblePeak`` |

**May import:** OverlayFoundation, MovieContainer and Telemetry.
