// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `MovieDetails` tells when, where and with which camera a video was recorded.
///
/// ## Purpose
///
/// Helps to find the right video, and to place telemetry from another device beside it. All of it
/// is a hint, because cameras often have a wrong clock.
public struct MovieDetails: Hashable, Sendable {
  /// `date` is when the video was recorded.
  ///
  /// `StatedTime?`. `nil` if the file does not tell. Some devices state the end of the recording,
  /// and a GoPro states the start of the first part in all parts of a long recording.
  public let date: StatedTime?

  /// `camera` is the name of the device.
  ///
  /// `String?`. Maker and model. `nil` if the file does not tell.
  public let camera: String?

  /// `place` is where the recording started.
  ///
  /// `Coordinate?`. `nil` if the file does not tell.
  public let place: Coordinate?

  /// `init(_:)` collects the details from the index of a video.
  ///
  /// - Parameter index: `[Box]`. The content of the box `moov`. Everything that cannot be
  ///   understood is left out.
  init(_ index: [Box]) {
    let texts = FileTexts(index)
    date =
      texts.first(of: ["com.apple.quicktime.creationdate", "©day", "date"]) {
        StatedTime(iso8601: $0)
      } ?? Self.date(in: index["mvhd"])
    camera = Self.camera(in: texts)
    place =
      texts.first(of: ["com.apple.quicktime.location.ISO6709", "©xyz"]) {
        Self.known(Coordinate(iso6709: $0))
      } ?? Self.known(Self.place(in: index["udta"]?.boxes()["loci"]))
  }

  /// `date(in:)` reads the date in the header of the video.
  ///
  /// - Parameter header: `ByteView?`. The content of the box `mvhd`.
  /// - Returns: `StatedTime?`. Without a time zone, because many cameras write local time although
  ///   it should be UTC. `nil` if the date is zero.
  private static func date(in header: ByteView?) -> StatedTime? {
    guard let header, let version = try? header.number(at: 0, as: UInt8.self),
      let seconds = version == 1
        ? try? header.number(at: 4, as: Int64.self)
        : (try? header.number(at: 4, as: UInt32.self)).map({ Int64($0) }),
      seconds > 0
    else { return nil }
    let yearsBefore1970: Int64 = 2_082_844_800
    let start = seconds < yearsBefore1970 ? 0 : yearsBefore1970
    return ClockTime(count: seconds - start, timescale: 1).map { StatedTime($0) }
  }

  /// `camera(in:)` puts together the name of the device.
  ///
  /// - Parameter texts: `FileTexts`. What the file tells.
  /// - Returns: `String?`. The maker is left out if the model starts with the same word.
  private static func camera(in texts: FileTexts) -> String? {
    let name = { (text: String) -> String? in
      let words = text.split(whereSeparator: \.isWhitespace)
      return words.isEmpty ? nil : words.joined(separator: " ")
    }
    let make = texts.first(
      of: ["com.apple.quicktime.make", "com.android.manufacturer", "©mak"], as: name)
    let model = texts.first(
      of: ["com.apple.quicktime.model", "com.android.model", "©mod"], as: name)
    guard let make, let model else { return make ?? model }
    return model.lowercased().hasPrefix(make.lowercased()) ? model : "\(make) \(model)"
  }

  /// `place(in:)` reads a place as phones and macOS write it in MP4 files.
  ///
  /// - Parameter location: `ByteView?`. The content of the box `loci`. A name of any length is
  ///   before the numbers, mostly in UTF-8. In UTF-16, it starts with a mark.
  /// - Returns: `Coordinate?`. `nil` if there is no such place.
  private static func place(in location: ByteView?) -> Coordinate? {
    guard let named = try? location?.rest(from: 6),
      let mark = try? named.number(at: 0, as: UInt16.self)
    else { return nil }
    let end =
      [0xFEFF, 0xFFFE].contains(mark)
      ? (try? named.numbers(at: 0, count: named.count / 2, as: UInt16.self))?
        .firstIndex(of: 0).map { $0 * 2 + 2 }
      : (try? named.numbers(at: 0, count: named.count, as: UInt8.self))?
        .firstIndex(of: 0).map { $0 + 1 }
    guard let end, let numbers = try? named.numbers(at: end + 1, count: 2, as: Int32.self)
    else { return nil }
    return Coordinate(
      latitude: Double(numbers[1]) / 65_536, longitude: Double(numbers[0]) / 65_536)
  }

  /// `known(_:)` leaves out the place where latitude and longitude are zero.
  ///
  /// - Parameter place: `Coordinate?`. A place from a file.
  /// - Returns: `Coordinate?`. `nil` for that place, which is in the sea. Cameras write it when
  ///   they do not know where they are.
  private static func known(_ place: Coordinate?) -> Coordinate? {
    place?.latitude == 0 && place?.longitude == 0 ? nil : place
  }
}
