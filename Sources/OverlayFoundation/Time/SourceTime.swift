// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `SourceTimeline` names the timeline of one recording with telemetry.
///
/// ## Purpose
///
/// Keeps the time of a recording apart from the time of the video it is shown on. The two may start
/// at different moments, and run at different speeds.
public enum SourceTimeline {}

/// `SourceTime` is a moment in a recording with telemetry.
///
/// `TimePoint`. Counted from the start of the recording.
public typealias SourceTime = TimePoint<SourceTimeline>
