// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `TrackTimeline` names the timeline of one track in a video file.
///
/// ## Purpose
///
/// Pictures, sound and telemetry each count from a start of their own. This keeps their times apart
/// from the time of the video, which can begin later. ``TrackSegment`` converts between them.
public enum TrackTimeline {}

/// `TrackTime` is a moment in a track.
///
/// `TimePoint`. Counted from the start of the track.
public typealias TrackTime = TimePoint<TrackTimeline>
