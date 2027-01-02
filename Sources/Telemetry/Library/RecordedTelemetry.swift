// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
import MovieContainer
public import OverlayFoundation

/// `RecordedTelemetry` reads the telemetry of a video when it is needed.
///
/// ## Purpose
///
/// A camera writes one small piece of telemetry for each second, between the pictures. A hard disk
/// has to go to each of them, which takes many seconds for a long recording. So the video can be
/// seen before, and the disk serves the player first.
public actor RecordedTelemetry {
  /// `Reader` is somebody who waits for the telemetry.
  ///
  /// Each of them can give up, and the others still get their answer.
  private typealias Reader = CheckedContinuation<Result<GoProRecording, FileError>, Never>

  /// `camera` is the name of the model.
  ///
  /// `String?`. Such as "HERO9 Black". `nil` if the camera did not write it.
  public nonisolated let camera: String?

  /// `settings` is how the camera was set.
  ///
  /// `[SettingKind: SettingValue]`. Empty if the camera did not write it.
  public nonisolated let settings: [SettingKind: SettingValue]

  /// `highlights` are the moments that were marked while recording.
  ///
  /// `[Highlight]`. In the order of time.
  public nonisolated let highlights: [Highlight]

  /// `exposures` tells which part of a long recording this is.
  ///
  /// `Range<Int>?`. As in ``GoProRecording/exposures(in:)``.
  nonisolated let exposures: Range<Int>?

  /// `movie` is the video.
  ///
  /// `MovieFile`. The open file.
  private let movie: MovieFile

  /// `recording` is everything, as soon as it was read.
  ///
  /// `GoProRecording?`. It is kept, because several parts of the app need it.
  private var recording: GoProRecording?

  /// `work` reads.
  ///
  /// `Task<Void, Never>?`. `nil` if nobody waits.
  private var work: Task<Void, Never>?

  /// `readers` are all who wait.
  ///
  /// `[Int: Reader]`. By their number.
  private var readers: [Int: Reader] = [:]

  /// `count` is how many have waited so far.
  ///
  /// `Int`. The next one gets this number.
  private var count = 0

  /// `init(of:)` looks at both ends of the telemetry, on another thread than that of the interface.
  ///
  /// - Parameter movie: `MovieFile`. The open video.
  /// - Throws: `FileError`. If the disk does not deliver, or if the task was cancelled. Damage is
  ///   no reason to stop.
  @concurrent init(of movie: MovieFile) async throws(FileError) {
    self.movie = movie
    let header = GoProHeader(movie.userData)
    (camera, settings, highlights) = (header.camera, header.settings, header.highlights)
    exposures = try await GoProRecording.exposures(in: movie)
  }

  /// `deinit` stops reading, because nobody needs it any more.
  deinit {
    work?.cancel()
  }

  /// `recording(asPartOf:courtesy:)` returns everything that the camera has measured.
  ///
  /// It is read at the first time only. This goes on until nobody waits any more.
  ///
  /// - Parameters:
  ///   - total: `ProgressManager?`. Told how much is done, as one of its parts. `nil` if nobody
  ///     wants to know. If somebody else has started it already, this only learns about the end.
  ///   - courtesy: `DiskCourtesy`. Lets a player use the disk first. That of the one who starts
  ///     it counts.
  /// - Returns: `GoProRecording`. Without streams if the video has none that the app understands.
  /// - Throws: `FileError`. If the disk does not deliver, or if the task was cancelled. The next
  ///   one who asks can have more luck.
  public func recording(
    asPartOf total: ProgressManager? = nil, courtesy: DiskCourtesy = DiskCourtesy()
  ) async throws(FileError) -> GoProRecording {
    if let recording {
      total?.complete(count: 1)
      return recording
    }
    guard !Task.isCancelled else { throw .cancelled }
    let isFirst = work == nil
    if isFirst { read(total, with: courtesy) }
    let number = count
    count += 1
    let result = await withTaskCancellationHandler {
      await withCheckedContinuation { readers[number] = $0 }
    } onCancel: {
      Task { await leave(number) }
    }
    if !isFirst { total?.complete(count: 1) }
    return try result.get()
  }

  /// `read(_:with:)` starts to read.
  ///
  /// - Parameters:
  ///   - total: `ProgressManager?`. Told how much is done.
  ///   - courtesy: `DiskCourtesy`. Lets a player use the disk first.
  private func read(_ total: ProgressManager?, with courtesy: DiskCourtesy) {
    work = Task { [weak self, movie] in
      let result = await Result { () async throws(FileError) in
        try await GoProRecording(
          movie, progress: total?.subprogress(assigningCount: 1), courtesy: courtesy)
      }
      if !Task.isCancelled { await self?.finish(result) }
    }
  }

  /// `finish(_:)` gives the result to all who wait.
  ///
  /// - Parameter result: `Result<GoProRecording, FileError>`. The telemetry, or what went wrong.
  private func finish(_ result: Result<GoProRecording, FileError>) {
    recording = try? result.get()
    work = nil
    for reader in readers.values { reader.resume(returning: result) }
    readers = [:]
  }

  /// `leave(_:)` lets somebody go who does not want to wait any more.
  ///
  /// - Parameter number: `Int`. Who it is. Nothing happens if this one has left already.
  private func leave(_ number: Int) {
    readers.removeValue(forKey: number)?.resume(returning: .failure(.cancelled))
    guard readers.isEmpty else { return }
    work?.cancel()
    work = nil
  }
}
