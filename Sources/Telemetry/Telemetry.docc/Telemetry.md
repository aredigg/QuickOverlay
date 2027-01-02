# ``Telemetry``

What cameras, watches and phones have recorded, and how it is read and written.

## Overview

This module holds the common telemetry model, one reader for each file format, and the writers for GPX and similar formats. It keeps values as they were recorded. Cleaning and calculation belong in TelemetryAnalysis.

| Subject | Start with |
|---|---|
| What was measured | ``MeasurementKind``, ``MeasurementValues`` |
| Settings and marks | ``SettingKind``, ``SettingValue``, ``Highlight`` |
| Special readings | ``SatelliteFix``, ``Face``, ``Scene``, ``Hue`` |
| Videos with their telemetry | ``RecordedVideo``, ``VideoLoader``, ``RecordedTelemetry`` |
| Reading for a player, and without disturbing it | ``PictureStorage``, ``DiskCourtesy`` |
| Long recordings in several files | ``JoinedVideo``, ``Chapter`` |
| Telemetry from a GoPro | ``GoProRecording``, ``GoProStream``, ``GoProReadings``, ``GoProColumn`` |

**May import:** OverlayFoundation and MovieContainer.
