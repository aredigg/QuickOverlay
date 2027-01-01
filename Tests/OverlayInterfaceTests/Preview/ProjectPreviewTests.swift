// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MediaPipeline
import MovieContainer
import Observation
import OverlayFoundation
import OverlayModel
import QuartzCore
import SwiftUI
import Telemetry
import TestSupport
import Testing

@testable import OverlayInterface

/// `ProjectPreviewTests` guards that the user sees the recording that was chosen.
///
/// A video is only seen if there is a window. So some of this cannot be tested while the display is
/// asleep or locked.
@Suite(.timeLimit(.minutes(1))) @MainActor struct ProjectPreviewTests {
  /// `films()` writes videos with a single picture.
  ///
  /// - Returns: `TemporaryFolder`. "wide" and "high" can be played. "strange" is stored in a way
  ///   that nobody knows.
  /// - Throws: `any Error`. If this Mac cannot write them.
  private func films() async throws -> TemporaryFolder {
    let folder = try TemporaryFolder()
    for (name, width, height) in [("wide", 320, 90), ("high", 180, 320)] {
      let picture = try TestFootage().picture(width: width, height: height) { _, _ in 1 }
      try await TestFilm().write([picture], to: folder.place.appending(path: name + ".mov"))
    }
    var video = TestVideo()
    video.add([[1]], lasting: 1000, as: .pictures(width: 320, height: 180))
    try Data(video.bytes).write(to: folder.place.appending(path: "strange.mov"))
    return folder
  }

  /// `workspace(with:from:)` makes a project.
  ///
  /// - Parameters:
  ///   - names: `[String]`. The names of the films, in this order.
  ///   - folder: `URL`. Where they are.
  /// - Returns: `ProjectWorkspace`. All files are open.
  private func workspace(with names: [String], from folder: URL) async -> ProjectWorkspace {
    let workspace = ProjectWorkspace(OverlayProject())
    for name in names {
      workspace.add([folder.appending(path: name + ".mov")])
      let states = Observations { workspace.media.progress == nil }
      for await isReady in states where isReady { break }
    }
    return workspace
  }

  /// `theOldPictureStaysUntilTheNewOneIsThere()` fails if the window is black for a moment when the
  /// user selects another recording, or if the video is distorted.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the films.
  @Test(.enabled(if: TestWindow.isAwake))
  func theOldPictureStaysUntilTheNewOneIsThere() async throws {
    let folder = try await films()
    let workspace = await workspace(with: ["high", "wide", "strange"], from: folder.place)
    let (preview, clips) = (workspace.preview, workspace.project.snapshot.clips)
    let content = NSHostingView(rootView: PreviewArea(workspace))
    content.sizingOptions = []
    let window = TestWindow(with: content, left: 40)
    defer { window.close() }
    await preview.show(clips[0])
    let first = try #require(preview.visible)
    #expect(first.name == "high" && preview.next == nil && !preview.isOpening)
    #expect(place(of: first, in: content) == CGRect(x: 11, y: 0, width: 10, height: 18))
    #expect(first.screen.layer.drawableSize == CGSize(width: 10, height: 18))
    while content.layer?.hitTest(CGPoint(x: 8, y: 4)) != first.screen.layer {
      try await Task.sleep(for: .milliseconds(5))
    }

    let work = Task { await preview.show(clips[1]) }
    let states = Observations { (preview.visible, preview.visible?.screen.state, preview.next) }
    var isPrepared = false
    for await (visible, state, next) in states {
      content.layoutSubtreeIfNeeded()
      #expect(state == .showing)
      #expect(videos(in: content.layer).last == visible?.screen.layer)
      isPrepared = isPrepared || next?.screen.layer.superlayer != nil
      if visible?.name == "wide" { break }
    }
    await work.value
    let second = try #require(preview.visible)
    #expect(isPrepared && second.name == "wide" && preview.next == nil)
    #expect(place(of: second, in: content) == CGRect(x: 0, y: 4, width: 32, height: 9))

    await preview.show(clips[2])
    #expect(preview.visible == nil && preview.problem != nil)
    await preview.show(clips[1])
    #expect(preview.visible != nil && preview.problem == nil)
    await preview.show(nil)
    #expect(preview.visible == nil && preview.problem == nil)
  }

  /// `aSpeedDialIsOnTheVideo(isMeasured:)` fails if the speed is not on a video of a GoPro from its
  /// first picture on, if the dial does not fit the shape of the video, or if a dial is on a video
  /// without speed.
  ///
  /// - Parameter isMeasured: `Bool`. If `true`, the camera knew how fast it was.
  /// - Throws: `any Error`. If this Mac cannot write or play the film.
  @Test(arguments: [true, false]) func aSpeedDialIsOnTheVideo(isMeasured: Bool) async throws {
    let folder = try TemporaryFolder()
    let file = folder.place.appending(path: "ride.mov")
    let picture = try TestFootage().picture(width: 180, height: 320) { _, _ in 1 }
    try await TestFilm().write([picture], to: file)
    var film = TestVideo(continuing: [UInt8](try Data(contentsOf: file)))
    var recording = TestRecording()
    recording.sensors = isMeasured ? [.speed] : []
    recording.addTelemetry(of: 0..<1, to: &film)
    try Data(film.bytes).write(to: file)
    let workspace = await workspace(with: ["ride"], from: folder.place)
    let (preview, clip) = (workspace.preview, workspace.project.snapshot.clips[0])
    let work = Task.immediate { await preview.show(clip) }
    while preview.next == nil { try await Task.sleep(for: .milliseconds(1)) }
    let (start, typesetter) = (VideoTime(nanoseconds: 0), Typesetter())
    let list = preview.next?.screen.overlay?.list(at: start, with: typesetter)
    work.cancel()
    let video = JoinedVideo(clip.files.compactMap(workspace.media.video))
    let measured = try await video.measurements(of: [.groundSpeed]).values
    let dial = GaugeOverlay(speedIn: measured, space: [1080, 1920], locale: .current)
    #expect(list == dial?.list(at: start, with: typesetter) && (list != nil) == isMeasured)
  }

  /// `videos(in:)` finds all videos in a window.
  ///
  /// If the Mac is busy, a wheel is in front of them.
  ///
  /// - Parameter layer: `CALayer?`. What fills the window.
  /// - Returns: `[CALayer]`. The one that covers the others is the last one.
  private func videos(in layer: CALayer?) -> [CALayer] {
    guard let layer, !layer.isHidden else { return [] }
    return layer is CAMetalLayer ? [layer] : (layer.sublayers ?? []).flatMap(videos)
  }

  /// `place(of:in:)` tells where a recording is seen.
  ///
  /// - Parameters:
  ///   - clip: `OpenClip`. The recording.
  ///   - content: `NSView`. What fills the window.
  /// - Returns: `CGRect?`. In pixels of the display. `nil` if it is not in the window.
  private func place(of clip: OpenClip, in content: NSView) -> CGRect? {
    guard let root = content.layer else { return nil }
    let (layer, scale) = (clip.screen.layer, root.contentsScale)
    return layer.convert(layer.bounds, to: root)
      .applying(CGAffineTransform(scaleX: scale, y: scale))
  }

  /// `aHastyChoiceLeavesNothingBehind()` fails if another recording is seen than the last one that
  /// the user has chosen, or if the others stay in memory.
  ///
  /// Holding down an arrow key selects thirty recordings in a second. Opening one takes longer.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the films.
  @Test func aHastyChoiceLeavesNothingBehind() async throws {
    let folder = try await films()
    let workspace = await workspace(with: ["high", "wide"], from: folder.place)
    let (preview, clips) = (workspace.preview, workspace.project.snapshot.clips)
    let opened = NSHashTable<CALayer>.weakObjects()
    var work: Task<Void, Never>?
    for turn in 0..<12 {
      work?.cancel()
      let clip = clips[turn % 2]
      work = Task.immediate { await preview.show(clip) }
      let end = ContinuousClock.now + .milliseconds(turn * 20)
      while ContinuousClock.now < end {
        if let next = preview.next {
          #expect(next.name == clip.name)
          opened.add(next.screen.layer)
        }
        try await Task.sleep(for: .milliseconds(2))
      }
    }
    while preview.next == nil { try await Task.sleep(for: .milliseconds(1)) }
    #expect(preview.next?.name == "wide" && preview.visible == nil)
    #expect(workspace.shown?.name == "wide")
    work?.cancel()
    await preview.show(nil)
    #expect(preview.next == nil)
    while !opened.allObjects.isEmpty { try await Task.sleep(for: .milliseconds(1)) }
  }

  /// `aClosedWindowOpensNothing(isPrepared:)` fails if a recording stays in memory because its
  /// window was closed while the recording was being opened, or if another one is opened
  /// afterwards.
  ///
  /// macOS can hold on to a closed window for a while. Then its views still ask for recordings.
  ///
  /// - Parameter isPrepared: `Bool`. If `true`, the recording is only waiting for its first picture
  ///   when the window is closed. If `false`, its files are being opened.
  /// - Throws: `any Error`. If this Mac cannot write the films.
  @Test(arguments: [false, true]) func aClosedWindowOpensNothing(isPrepared: Bool) async throws {
    let folder = try await films()
    let workspace = await workspace(with: ["high", "wide"], from: folder.place)
    let (preview, clips) = (workspace.preview, workspace.project.snapshot.clips)
    async let early: Void = preview.show(clips[0])
    while isPrepared ? preview.next == nil : !preview.isOpening {
      try await Task.sleep(for: .microseconds(100))
    }
    weak let layer = preview.next?.screen.layer
    #expect(isPrepared == (layer != nil))
    preview.close()
    await early
    #expect(preview.next == nil && !preview.isOpening)
    while layer != nil { try await Task.sleep(for: .milliseconds(1)) }
    await preview.show(clips[1])
    preview.prepare(clips[1])
    #expect(preview.next == nil && !preview.isOpening && !preview.isPrepared)
  }

  /// `anEjectedRecordingIsGivenUp(isPrepared:)` fails if a disk cannot be ejected because a
  /// recording is still being opened, or if this recording is seen afterwards nevertheless.
  ///
  /// Nobody can see the window here. Then its views may not notice that the files are closed. If
  /// another disk is ejected, the recording must go on being opened.
  ///
  /// - Parameter isPrepared: `Bool`. If `true`, the recording is only waiting for its first
  ///   picture. If `false`, its files are being opened.
  /// - Throws: `any Error`. If this Mac cannot write the films.
  @Test(arguments: [false, true]) func anEjectedRecordingIsGivenUp(isPrepared: Bool) async throws {
    let folder = try await films()
    let workspace = await workspace(with: ["high", "wide"], from: folder.place)
    let (preview, clips) = (workspace.preview, workspace.project.snapshot.clips)
    async let early: Void = preview.show(clips[0])
    while isPrepared ? preview.next == nil : !preview.isOpening {
      try await Task.sleep(for: .microseconds(100))
    }
    weak let player = preview.next?.player
    workspace.letGo(of: try #require(Disk(of: URL(filePath: "/dev/null"))))
    #expect(isPrepared == (player != nil) && preview.isOpening)
    workspace.letGo(of: try #require(Disk(of: folder.place)))
    await early
    #expect(preview.next == nil && preview.visible == nil && !preview.isOpening)
    while player != nil { try await Task.sleep(for: .milliseconds(1)) }
  }

  /// `aChoiceIsNeverGivenUp()` fails if a recording that the user has just chosen is given up,
  /// because the one before does not need another one to follow any more.
  ///
  /// - Throws: `any Error`. If this Mac cannot write or play the films.
  @Test func aChoiceIsNeverGivenUp() async throws {
    let folder = try await films()
    let workspace = await workspace(with: ["high", "wide"], from: folder.place)
    let (preview, clips) = (workspace.preview, workspace.project.snapshot.clips)
    let work = Task.immediate { await preview.show(clips[1]) }
    preview.prepare(clips[0])
    preview.prepare(nil)
    while preview.next == nil { try await Task.sleep(for: .milliseconds(1)) }
    #expect(preview.next?.name == "wide" && preview.isOpening && !preview.isPrepared)
    work.cancel()
  }

  /// `everyProblemIsExplained()` fails if the window stays black without a word when a recording
  /// cannot be seen, or if the message stays when the user selects another one.
  ///
  /// The reason for a missing file is known already. So this must not wait for it, or tell another.
  ///
  /// - Throws: `any Error`. If this Mac cannot write the films.
  @Test func everyProblemIsExplained() async throws {
    let folder = try await films()
    let workspace = await workspace(with: ["strange", "wide"], from: folder.place)
    let (preview, clips) = (workspace.preview, workspace.project.snapshot.clips)
    await preview.show(clips[0])
    #expect(preview.error is PlaybackError)
    #expect(preview.next == nil && preview.visible == nil && !preview.isOpening)
    let work = Task.immediate { await preview.show(clips[1]) }
    #expect(preview.error == nil && preview.isOpening)
    while preview.next == nil { try await Task.sleep(for: .milliseconds(1)) }
    work.cancel()
    let closed = ProjectWorkspace(workspace.project).preview
    await closed.show(clips[1])
    #expect(closed.next == nil && closed.problem == nil && !closed.isOpening)
    closed.prepare(clips[0])
    closed.goOn(with: clips[0], at: 1)
    #expect(!closed.isPrepared && !closed.isOpening && closed.speedAfterOpening == nil)
  }
}
