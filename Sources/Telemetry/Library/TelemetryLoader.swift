// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import Foundation
public import MovieContainer
public import OverlayFoundation

/// `TelemetryLoader` opens many files at the same time.
///
/// ## Purpose
///
/// People drop a whole folder on the app. Each recording can be used as soon as it is ready, and a
/// damaged file does not stop the others.
public struct TelemetryLoader: Sendable {
  /// `LoadedFile` is a file that is finished.
  ///
  /// ## Purpose
  ///
  /// Files are not finished in the order in which they were chosen, so each one says which it is.
  public struct LoadedFile: Sendable {
    /// `place` is where the file is.
    ///
    /// `URL`. The same as the one that was chosen.
    public let place: URL

    /// `result` is what the app found.
    ///
    /// `Result<GoProRecording, MovieError>`. The recording, or the reason why there is none.
    public let result: Result<GoProRecording, MovieError>
  }

  /// `largestCount` is how many files are read at the same time.
  ///
  /// `Int`. Each one is also read at eight places at the same time.
  private static let largestCount = 4

  /// `open` opens a file.
  ///
  /// `(URL) async throws(FileError) -> any ReadableFile`. A file on a disk, or one that a test
  /// has invented.
  private let open: @Sendable (URL) async throws(FileError) -> any ReadableFile

  /// `init(open:)` creates a loader.
  ///
  /// - Parameter open: `(URL) async throws(FileError) -> any ReadableFile`. Opens a file. One on a
  ///   disk if it is left out.
  public init(
    open: @escaping @Sendable (URL) async throws(FileError) -> any ReadableFile = {
      (place) async throws(FileError) in try await DiskFile(place)
    }
  ) {
    self.open = open
  }

  /// `load(_:progress:use:)` opens files, and hands over each one as soon as it is ready.
  ///
  /// If the task is cancelled, this ends soon, and no more files are handed over.
  ///
  /// - Parameters:
  ///   - places: `[URL]`. Where the files are. The first ones are started first.
  ///   - progress: `consuming Subprogress`. Told how much is done. All files count the same, and
  ///     one that cannot be opened is done too.
  ///   - use: `nonisolated(nonsending) (LoadedFile) async -> Void`. Gets each file, one after the
  ///     other. Runs where this function was called, for example on the main actor.
  public nonisolated(nonsending) func load(
    _ places: [URL], progress: consuming Subprogress,
    use: nonisolated(nonsending) (LoadedFile) async -> Void
  ) async {
    let total = progress.start(totalCount: places.count)
    await withTaskGroup(of: LoadedFile.self) { group in
      var waiting = places[...]
      for _ in 0..<Self.largestCount { start(&waiting, in: &group, of: total) }
      while let file = await group.next(), !Task.isCancelled {
        start(&waiting, in: &group, of: total)
        await use(file)
      }
      group.cancelAll()
    }
  }

  /// `start(_:in:of:)` starts the next file, if there is one.
  ///
  /// - Parameters:
  ///   - waiting: `inout ArraySlice<URL>`. The files that are not started yet.
  ///   - group: `inout TaskGroup<LoadedFile>`. Where the work is done.
  ///   - total: `ProgressManager`. Counts the finished files.
  private func start(
    _ waiting: inout ArraySlice<URL>, in group: inout TaskGroup<LoadedFile>,
    of total: ProgressManager
  ) {
    guard let place = waiting.popFirst() else { return }
    group.addTask {
      LoadedFile(
        place: place,
        result: await recording(at: place, progress: total.subprogress(assigningCount: 1)))
    }
  }

  /// `recording(at:progress:)` opens one file.
  ///
  /// - Parameters:
  ///   - place: `URL`. Where the file is.
  ///   - progress: `consuming Subprogress`. Told how much is done.
  /// - Returns: `Result<GoProRecording, MovieError>`. The recording, or the reason why there is
  ///   none.
  private func recording(
    at place: URL, progress: consuming Subprogress
  ) async -> Result<GoProRecording, MovieError> {
    let file: any ReadableFile
    do throws(FileError) {
      file = try await open(place)
    } catch {
      return .failure(.unreadable(error))
    }
    do throws(MovieError) {
      return .success(try await GoProRecording(from: file, progress: progress))
    } catch {
      return .failure(error)
    }
  }
}
