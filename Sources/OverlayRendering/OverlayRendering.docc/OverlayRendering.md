# ``OverlayRendering``

Everything that turns an overlay into pixels.

## Overview

This is the lowest module that uses Metal. Preview and export both draw through it, so that they always look the same.

| Subject | Start with |
|---|---|
| Drawing | ``GraphicsProcessor``, ``FrameRenderer`` |
| Pictures | ``PictureSize``, ``PictureEncoding``, ``DrawnPicture`` |
| Errors | ``RenderingError`` |

Inside the module, `DrawingPlan` decides what is drawn, `OutlineStore` and `ImageStore` keep letters, free shapes and images ready, and `FrameSlot` tells the graphics processor. The folder `Metal` holds the programs that run there.

**May import:** OverlayFoundation, MovieContainer, Telemetry, Cartography and OverlayModel.
