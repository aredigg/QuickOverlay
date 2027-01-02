# ``OverlayRendering``

Everything that turns an overlay into pixels.

## Overview

This is the lowest module that uses Metal. Preview and export both draw through it, so that they always look the same. A video is drawn in the same step as the overlay on top of it.

| Subject | Start with |
|---|---|
| Drawing | ``GraphicsProcessor``, ``FrameRenderer`` |
| Drawing onto the screen | ``ScreenRenderer`` |
| Pictures | ``PictureSize``, ``PictureEncoding``, ``DrawnPicture`` |
| What is behind the overlay | ``Backdrop``, ``VideoPicture`` |
| Errors | ``RenderingError`` |

Inside the module, `DrawingPlan` decides what is drawn, `OutlineStore` and `ImageStore` keep letters, free shapes and images ready, `SurfaceStore` does the same with the memory of a video, `VideoColors` knows what the numbers of a video mean, and `FrameSlot` tells the graphics processor. Three of them are in use at the same time, which `FrameSlots` holds together. The folder `Metal` holds the programs that run there.

**May import:** OverlayFoundation, MovieContainer, Telemetry, Cartography and OverlayModel.
