# ``OverlayInterface``

The views of the app, shared by Mac, iPhone and iPad.

## Overview

This is the only module that uses SwiftUI. Parts that exist only on the Mac, such as the menu bar and the windows around these views, belong in the folder App.

| Subject | Start with |
|---|---|
| Everything that belongs to one window | ``ProjectWorkspace`` |
| The recording that is seen | ``ProjectPreview`` |
| Playing it | ``Playback`` |
| The content of a window | ``ProjectView`` |

**May import:** all other modules.
