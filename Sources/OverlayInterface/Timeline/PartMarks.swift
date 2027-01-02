// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MovieContainer
import OverlayFoundation
import OverlayModel
import SwiftUI

/// `PartMarks` shows on the timeline which part will be exported, and lets the user change it.
///
/// ## Purpose
///
/// There is a handle at each end, as in other apps that cut videos. What is left out is dimmed.
/// While a handle is moved, the video shows the picture at which the part will begin or end.
struct PartMarks: View {
  /// `handleWidth` is how wide a handle is.
  ///
  /// `Double`. In points.
  private static let handleWidth = 7.0

  /// `scale` tells where each moment is.
  ///
  /// `TimelineScale`. What is seen.
  private let scale: TimelineScale

  /// `playback` marks the part.
  ///
  /// `Playback`. It stands still while a handle is moved.
  private let playback: Playback

  /// `times` tells when each picture appears.
  ///
  /// `PictureTimes`. The part begins and ends with a whole picture.
  private let times: PictureTimes

  /// `moved` is the part as it would be if the user let go now.
  ///
  /// `ChosenPart?`. `nil` while no handle is moved.
  @State private var moved: ChosenPart?

  /// `init(on:of:at:)` creates the view.
  ///
  /// - Parameters:
  ///   - scale: `TimelineScale`. Tells where each moment is.
  ///   - playback: `Playback`. Marks the part.
  ///   - times: `PictureTimes`. When each picture appears.
  init(on scale: TimelineScale, of playback: Playback, at times: PictureTimes) {
    self.scale = scale
    self.playback = playback
    self.times = times
  }

  /// `body` is the dimmed space with the handles beside it.
  ///
  /// `some View`. Everything between the handles can still be clicked.
  var body: some View {
    let part = moved ?? playback.visiblePart
    let first = part.first ?? VideoTime(nanoseconds: 0)
    let start = scale.place(of: first)
    let end = scale.place(of: part.last.map(end) ?? times.end)
    ZStack(alignment: .topLeading) {
      dimmed(from: 0, to: start)
      dimmed(from: end, to: scale.width)
      handle(.startOfPart, at: start, time: first, isMarked: part.first != nil) { part, time in
        part.begin(at: time)
      } mark: {
        playback.markStart()
      }
      handle(
        .endOfPart, at: end - Self.handleWidth, time: part.last ?? times.end,
        isMarked: part.last != nil
      ) { part, time in
        part.end(at: time)
      } mark: {
        playback.markEnd()
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .coordinateSpace(.named(Self.space))
  }

  /// `space` is the name of the space in which the mouse is measured.
  ///
  /// `String`. That of the timeline, and not of a handle, because a handle moves with the mouse.
  private static let space = "partMarks"

  /// `end(of:)` is when a picture disappears.
  ///
  /// - Parameter time: `VideoTime`. When it appears.
  /// - Returns: `VideoTime`. When the next one appears, or the end of the recording.
  private func end(of time: VideoTime) -> VideoTime {
    let next = times.index(at: time) + 1
    return next < times.starts.count ? times.starts[next] : times.end
  }

  /// `dimmed(from:to:)` covers what is left out.
  ///
  /// - Parameters:
  ///   - start: `Double`. In points from the left edge.
  ///   - end: `Double`. In points. Nothing is covered if it is before the start.
  /// - Returns: `some View`. Lets clicks through.
  private func dimmed(from start: Double, to end: Double) -> some View {
    let (left, right) = (max(start, 0), min(end, scale.width))
    return Rectangle().fill(.background).opacity(0.65)
      .frame(
        width: max(0, right - left), height: TimelinePicture.height - TimelinePicture.rulerHeight
      )
      .offset(x: left, y: TimelinePicture.rulerHeight)
      .allowsHitTesting(false)
  }

  /// `handle(_:at:time:isMarked:move:mark:)` is one end of the part.
  ///
  /// - Parameters:
  ///   - name: `LocalizedStringResource`. What it is.
  ///   - place: `Double`. Its left edge, in points.
  ///   - time: `VideoTime`. Where the part begins or ends.
  ///   - isMarked: `Bool`. `false` if this is the end of the recording itself.
  ///   - move: `(inout ChosenPart, VideoTime) -> Void`. Shows what would happen.
  ///   - mark: `() -> Void`. Marks the picture that is seen.
  /// - Returns: `some View`. Is beside the name of the file, and can be dragged.
  private func handle(
    _ name: LocalizedStringResource, at place: Double, time: VideoTime, isMarked: Bool,
    move: @escaping (inout ChosenPart, VideoTime) -> Void, mark: @escaping () -> Void
  ) -> some View {
    RoundedRectangle(cornerRadius: 2.5)
      .fill(isMarked ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
      .overlay { Capsule().fill(.background).frame(width: 1.5, height: 10) }
      .frame(width: Self.handleWidth, height: TimelinePicture.partHeight)
      .contentShape(.rect.inset(by: -3))
      #if os(macOS)
        .pointerStyle(.columnResize)
      #endif
      .help(name)
      .gesture(
        DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
          .onChanged { drag in
            if moved == nil { playback.interrupt(true) }
            let picture = times.starts[times.index(at: scale.time(at: drag.location.x))]
            var part = playback.visiblePart
            move(&part, picture)
            moved = part
            playback.go(to: picture)
          }
          .onEnded { _ in
            mark()
            moved = nil
            playback.interrupt(false)
          }
      )
      .allowsWindowActivationEvents()
      .accessibilityElement()
      .accessibilityLabel(Text(name))
      .accessibilityValue(Text(verbatim: time.spokenText()))
      .offset(x: place, y: TimelinePicture.rulerHeight)
  }
}
