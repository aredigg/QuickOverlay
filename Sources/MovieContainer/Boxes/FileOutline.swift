// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

/// `FileOutline` finds the outer boxes of a video file.
///
/// ## Purpose
///
/// A long video has hundreds of gigabytes, but its boxes can be found with a few short reads. Each
/// box tells where the next one starts.
struct FileOutline {
  /// `isMovie` tells if the file starts like a video.
  ///
  /// `Bool`. If it is `false`, no boxes are searched for.
  let isMovie: Bool

  /// `boxes` holds what was found.
  ///
  /// `[OuterBox]`. In the order of the file. The last one ends where the file ends if the file was
  /// cut off in the middle of its pictures.
  let boxes: [OuterBox]

  /// `problem` tells why the search ended before the end of the file.
  ///
  /// `FileError?`. `nil` if everything fits.
  let problem: FileError?

  /// `beginnings` holds the types that the first box of a video can have.
  ///
  /// `Set<FourCharacterCode>`. Any other start means that the file is not a video.
  private static let beginnings: Set<FourCharacterCode> = [
    "ftyp", "styp", "moov", "moof", "mdat", "free", "skip", "wide", "pnot", "sidx", "uuid",
  ]

  /// `largestCount` is the number of boxes after which the search is given up.
  ///
  /// `Int`. A day of video that is written in parts of half a second has fewer.
  private static let largestCount = 500_000

  /// `largestIndex` is the size from which on an index is not believed.
  ///
  /// `Int`. In bytes. Four hours of video need 20 megabytes, and this is 50 times as much.
  private static let largestIndex = 1_000_000_000

  /// `init(of:)` goes from box to box.
  ///
  /// Several headers are read at once if they are close together. That takes no longer than reading
  /// one.
  ///
  /// - Parameter file: `any ReadableFile`. The file to look at.
  /// - Throws: `FileError`. If the file is empty or cannot be read.
  init(of file: any ReadableFile) async throws(FileError) {
    guard file.size > 0 else { throw .incomplete }
    var window = try await Self.window(at: 0, of: file)
    var boxes: [OuterBox] = []
    var problem: FileError?
    var position = 0
    isMovie = (try? window.code(at: 4)).map(Self.beginnings.contains) ?? false
    while isMovie, problem == nil, file.size - position >= 8 {
      if position + 16 > window.position + window.count {
        window = try await Self.window(at: position, of: file)
      }
      do throws(FileError) {
        guard boxes.count < Self.largestCount else { throw .damaged(position: position) }
        let space = file.size - position
        let header = try BoxHeader(window.rest(from: position - window.position), space: space)
        let end = min(header.content.upperBound, space)
        problem = header.content.upperBound > space ? .incomplete : nil
        if problem == nil || header.type == "mdat" {
          let content = position + header.content.lowerBound..<position + end
          boxes.append(OuterBox(type: header.type, content: content))
        }
        position += end
      } catch {
        problem = error
      }
    }
    self.boxes = boxes
    self.problem = problem
  }

  /// `index(of:)` reads the box that describes everything else.
  ///
  /// - Parameter file: `any ReadableFile`. The file that this outline belongs to.
  /// - Returns: `MovieIndex?`. The content of the box `moov`. `nil` if there is none.
  /// - Throws: `FileError`. If it cannot be read, is too large to be true, or is too damaged.
  func index(of file: any ReadableFile) async throws(FileError) -> MovieIndex? {
    guard let place = boxes.first(where: { $0.type == "moov" })?.content else { return nil }
    guard place.count <= Self.largestIndex else { throw .damaged(position: place.lowerBound) }
    let content = ByteView(try await file.bytes(in: place), position: place.lowerBound)
    return try MovieIndex(content, fileSize: file.size)
  }

  /// `window(at:of:)` reads a small part of the file.
  ///
  /// - Parameters:
  ///   - position: `Int`. Where the part starts.
  ///   - file: `any ReadableFile`. The file to read.
  /// - Returns: `ByteView`. Four kilobytes, or fewer at the end of the file.
  /// - Throws: `FileError`. If the file cannot be read.
  private static func window(
    at position: Int, of file: any ReadableFile
  ) async throws(FileError) -> ByteView {
    let range = position..<min(position + 4096, file.size)
    return ByteView(try await file.bytes(in: range), position: position)
  }
}
