// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import MovieContainer
import OverlayFoundation
import Synchronization
import System
import TestSupport
import Testing

@testable import Telemetry

/// `RecordedTelemetryTests` guards that nobody waits for telemetry that is not needed yet, and that
/// reading it disturbs nothing else.
@Suite(.timeLimit(.minutes(1))) struct RecordedTelemetryTests {
  /// `content(seconds:)` creates a video of a GoPro.
  ///
  /// - Parameter seconds: `Int`. How long it is. It has one piece of telemetry for each second.
  /// - Returns: `[UInt8]`. The whole file.
  private func content(seconds: Int = 20) -> [UInt8] { TestRecording().file(0..<seconds) }

  /// `onlyBothEndsAreReadAtFirst()` fails if opening a long recording takes longer than opening a
  /// short one, because all of its telemetry is read.
  ///
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test func onlyBothEndsAreReadAtFirst() async throws {
    var reads: [Int] = []
    for seconds in [3, 20, 200] {
      let file = MemoryFile(content(seconds: seconds))
      let movie = try await MovieFile(file)
      let before = file.reads.count
      let telemetry = try await RecordedTelemetry(of: movie)
      #expect(telemetry.exposures == 0..<seconds * TestRecording.pictureRate)
      #expect(telemetry.camera == "HERO9 Black")
      reads.append(file.reads.count - before)
    }
    #expect(reads == [2, 2, 2])
  }

  /// `everythingIsReadOnlyOnce()` fails if two parts of the app read the same telemetry from the
  /// disk, at the same time or one after the other, or if one of them does not learn that it is
  /// done.
  ///
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test func everythingIsReadOnlyOnce() async throws {
    let file = MemoryFile(content())
    let sleepy = SleepyFile(file)
    let telemetry = try await RecordedTelemetry(of: MovieFile(sleepy))
    let before = file.reads.count
    sleepy.fallAsleep()
    let progress = (0..<3).map { _ in ProgressManager(totalCount: 1) }
    async let first = telemetry.recording(asPartOf: progress[0])
    async let second = telemetry.recording(asPartOf: progress[1])
    while sleepy.waitingCount < 8 { try await Task.sleep(for: .milliseconds(1)) }
    sleepy.wakeUp()
    let counts = [
      try await first, try await second, try await telemetry.recording(asPartOf: progress[2]),
    ]
    .map(\.streams.count)
    #expect(counts == [1, 1, 1] && file.reads.count - before == 20)
    #expect(progress.allSatisfy { $0.isFinished })
  }

  /// `readingGivesWayToThePlayer()` fails if telemetry keeps the disk busy while a video is played,
  /// or if it takes its time although nothing is played.
  ///
  /// The video would stand still for many seconds if the disk is slow.
  ///
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test func readingGivesWayToThePlayer() async throws {
    let file = SleepyFile(MemoryFile(content(seconds: 60)))
    let telemetry = try await RecordedTelemetry(of: MovieFile(file))
    let courtesy = DiskCourtesy()
    courtesy.giveWay(true)
    file.fallAsleep()
    async let count = telemetry.recording(courtesy: courtesy).streams.count
    for _ in 0..<3 {
      while file.waitingCount == 0 { try await Task.sleep(for: .milliseconds(1)) }
      for _ in 0..<1000 { await Task.yield() }
      #expect(file.waitingCount == 1)
      file.answerOne()
    }
    while file.waitingCount == 0 { try await Task.sleep(for: .milliseconds(1)) }
    courtesy.giveWay(false)
    file.answerOne()
    while file.waitingCount < 8 { try await Task.sleep(for: .milliseconds(1)) }
    courtesy.giveWay(true)
    for _ in 0..<7 { file.answerOne() }
    for _ in 0..<1000 { await Task.yield() }
    #expect(file.waitingCount == 1)
    file.wakeUp()
    #expect(try await count == 1)
  }

  /// `readingGoesOnUntilNobodyWaits()` fails if somebody gets nothing because another one has given
  /// up, or if the disk is still busy for a recording that nobody looks at any more.
  ///
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test func readingGoesOnUntilNobodyWaits() async throws {
    let file = MemoryFile(content())
    let sleepy = SleepyFile(file)
    let telemetry = try await RecordedTelemetry(of: MovieFile(sleepy))
    let before = file.reads.count
    sleepy.fallAsleep()
    let waiting = (0..<2).map { _ in Task { try await telemetry.recording().streams.count } }
    while sleepy.waitingCount < 8 { try await Task.sleep(for: .milliseconds(1)) }
    waiting[0].cancel()
    await #expect(throws: FileError.cancelled) { try await waiting[0].value }
    sleepy.wakeUp()
    #expect(try await waiting[1].value == 1)

    let another = try await RecordedTelemetry(of: MovieFile(sleepy))
    let opened = file.reads.count
    #expect(opened - before > 20)
    sleepy.fallAsleep()
    let hasty = Task { try await another.recording().streams.count }
    while sleepy.waitingCount < 8 { try await Task.sleep(for: .milliseconds(1)) }
    hasty.cancel()
    await #expect(throws: FileError.cancelled) { try await hasty.value }
    sleepy.wakeUp()
    for _ in 0..<1000 { await Task.yield() }
    #expect(file.reads.count == opened)
    #expect(try await another.recording().streams.count == 1)
  }

  /// `aFaultIsNotForEver()` fails if nobody learns that the telemetry cannot be read, or if it
  /// stays away although the disk is back.
  ///
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test func aFaultIsNotForEver() async throws {
    let bytes = content()
    let isGone = Mutex(false)
    let file = MemoryFile(size: bytes.count) { (range) throws(FileError) in
      if isGone.withLock({ $0 }) { throw .unreadable(.ioError) }
      return Array(bytes[range])
    }
    let telemetry = try await RecordedTelemetry(of: MovieFile(file))
    isGone.withLock { $0 = true }
    await #expect(throws: FileError.unreadable(.ioError)) { try await telemetry.recording() }
    isGone.withLock { $0 = false }
    #expect(try await telemetry.recording().streams.count == 1)
  }

  /// `progressIsShownWhileReading()` fails if nobody can see that it goes on, although the
  /// telemetry of a long recording takes a while.
  ///
  /// - Throws: `any Error`. If the video cannot be opened.
  @Test func progressIsShownWhileReading() async throws {
    let (bytes, progress) = (content(seconds: 300), ProgressManager(totalCount: 1))
    let seen = Mutex<[Double]>([])
    let file = MemoryFile(size: bytes.count) { range in
      seen.withLock { $0.append(progress.fractionCompleted) }
      return Array(bytes[range])
    }
    let telemetry = try await RecordedTelemetry(of: MovieFile(file))
    _ = try await telemetry.recording(asPartOf: progress)
    let steps = seen.withLock { $0 }
    #expect(steps.first == 0 && steps.contains { (0.2...0.8).contains($0) })
    #expect(progress.isFinished)
  }
}
