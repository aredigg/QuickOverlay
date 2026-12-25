# ``OverlayModel``

The project, its overlay items, and what each item wants to have drawn.

## Overview

This module decides what the overlay shows and where. An item returns a list of shapes and text for a given time. Turning that list into pixels belongs in OverlayRendering.

| Subject | Start with |
|---|---|
| What is drawn | ``DisplayList``, ``DisplayElement``, ``DisplayGroup``, ``DisplayTransform`` |
| Shapes and colors | ``DisplayShape``, ``Outline``, ``DisplayColor`` |
| Text | ``Typesetter``, ``TextLine``, ``TextStyle`` |

**May import:** OverlayFoundation, MovieContainer and Telemetry.
