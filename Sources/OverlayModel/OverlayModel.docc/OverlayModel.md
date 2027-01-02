# ``OverlayModel``

The project, its overlay items, and what each item wants to have drawn.

## Overview

This module decides what the overlay shows and where. An item returns a list of shapes and text for a given time. Turning that list into pixels belongs in OverlayRendering.

| Subject | Start with |
|---|---|
| The project | ``OverlayProject``, ``ProjectSnapshot``, ``ProjectClip``, ``ChosenPart``, ``MediaReference`` |
| Its open and missing videos | ``ProjectMedia``, ``RejectedFile``, ``MediaError`` |
| Its form on the disk | ``ProjectFile``, ``ProjectFileError`` |
| What is drawn | ``Overlay``, ``DisplayList``, ``DisplayElement``, ``DisplayGroup``, ``DisplayTransform`` |
| Shapes and colors | ``DisplayShape``, ``Outline``, ``DisplayColor``, ``ColorPrimaries`` |
| Text | ``Typesetter``, ``TextLine``, ``TextStyle``, ``FontFamily`` |
| Gauges | ``Gauge``, ``GaugeSubject``, ``GaugeScale``, ``GaugeReading``, ``GaugeLook`` |
| Styles of gauges | ``DigitGauge``, ``DialGauge``, ``BarGauge`` |
| Items on a video | ``OverlayItem``, ``ItemPlace``, ``ItemSettings``, ``ItemOverlay`` |
| Where they are | ``PlacementMode``, ``PlacementGrid``, ``ItemLayout``, ``ItemFrame``, ``SnappedMove``, ``ItemOrder`` |
| Gauges on a video | ``GaugeOverlay`` |
| What can be put on a video | ``ItemCatalog``, ``ItemClass``, ``ItemTemplate``, ``ItemMeasure``, ``GaugeStyle`` |

**May import:** OverlayFoundation, MovieContainer, Telemetry and TelemetryAnalysis.
