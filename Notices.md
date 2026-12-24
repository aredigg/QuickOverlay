# Notices

Parts of QuickOverlay build on the work of others. Thank you! Their licences ask us to show these notices.

| Part of QuickOverlay | Builds on | Licence |
|---|---|---|
| Distances and directions: `GeodesicSearch.swift` and `ArcIntegral.swift` in `Sources/OverlayFoundation/Position` | [GeographicLib](https://github.com/geographiclib/geographiclib-c) by Charles Karney | MIT |
| The list of signs for packed telemetry: `GPMFSign.swift` in `Sources/Telemetry/GoPro` | [gpmf-parser](https://github.com/gopro/gpmf-parser) by GoPro | MIT |
| Telemetry for tests: the files in `Tests/TelemetryTests/Data` | Sample recordings from [gpmf-parser](https://github.com/gopro/gpmf-parser) by GoPro. Those of the HERO7, HERO8 and MAX are the first three seconds of the telemetry in the sample videos | MIT |

The tests also use 182 lines from the [Test set for geodesics](https://zenodo.org/records/32156) by Charles Karney, which is in the public domain.

## GeographicLib

```
The MIT License (MIT).

Copyright (c) 2012-2025, Charles Karney

Permission is hereby granted, free of charge, to any person
obtaining a copy of this software and associated documentation
files (the "Software"), to deal in the Software without
restriction, including without limitation the rights to use, copy,
modify, merge, publish, distribute, sublicense, and/or sell copies
of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT.  IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
DEALINGS IN THE SOFTWARE.
```

## gpmf-parser

```
Copyright 2017 GoPro, Inc.

Permission is hereby granted, free of charge, to any person obtaining a
copy of this software and associated documentation files (the "Software"),
to deal in the Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, sublicense,
and/or sell copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included
in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
DEALINGS IN THE SOFTWARE.
```
