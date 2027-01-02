// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `ItemSettings` is what the user has decided about the contents of an item.
///
/// ## Purpose
///
/// Everything has a sensible choice of its own, which depends on the recording and on the region of
/// the Mac. So only what the user has changed is stored.
public struct ItemSettings: Codable, Hashable, Sendable {
  /// `Limits` are the ends of a scale.
  ///
  /// ## Purpose
  ///
  /// They only make sense together.
  public struct Limits: Codable, Hashable, Sendable {
    /// `lowest` is where the scale begins.
    ///
    /// `Double`. In the standard unit, so that it stays right when another unit is shown.
    public let lowest: Double

    /// `highest` is where it ends.
    ///
    /// `Double`. In the same unit.
    public let highest: Double

    /// `init(_:_:in:)` notes both ends, in any order.
    ///
    /// The result is `nil` if they are the same, or so large that no scale can show them.
    ///
    /// - Parameters:
    ///   - first: `Double`. One end.
    ///   - second: `Double`. The other end.
    ///   - unit: `MeasurementUnit`. The unit of both.
    public init?(_ first: Double, _ second: Double, in unit: MeasurementUnit) {
      let ends = [first, second].map(unit.standardValue(from:))
      (lowest, highest) = (min(ends[0], ends[1]), max(ends[0], ends[1]))
      guard isPossible else { return nil }
    }

    /// `isPossible` tells if a scale can show them.
    ///
    /// `Bool`. `false` if a file was damaged.
    var isPossible: Bool {
      highest - lowest >= 0.0001 && max(abs(lowest), abs(highest)) <= 1_000_000
    }
  }

  /// `title` is the name that stands on the item.
  ///
  /// `String?`. Empty for none. `nil` for that of the measurement, in the language of the app.
  public var title: String?

  /// `unit` is what the value is shown in.
  ///
  /// `MeasurementUnit?`. `nil` for the one that is usual in the region.
  public var unit: MeasurementUnit?

  /// `decimals` is how many places the number has after the decimal point.
  ///
  /// `Int?`. `nil` for what suits the measurement.
  public var decimals: Int?

  /// `changesPerSecond` is how often the number changes.
  ///
  /// `Int?`. `nil` for what suits the measurement. A needle always follows every picture.
  public var changesPerSecond: Int?

  /// `limits` are the ends of the scale.
  ///
  /// `Limits?`. `nil` for a scale that suits the whole recording.
  public var limits: Limits?

  /// `font` is the name of the font of all its texts.
  ///
  /// `String?`. `nil` for the font of macOS.
  public var font: String?

  /// `look` is what follows from this for a gauge.
  ///
  /// `GaugeLook`. The usual one with the font that the user has chosen.
  var look: GaugeLook {
    var look = GaugeLook.standard
    look.font = font
    return look
  }

  /// `init()` leaves everything to the app.
  public init() {}

  /// `isPossible` tells if the numbers can be used.
  ///
  /// `Bool`. `false` if a file was damaged.
  var isPossible: Bool {
    (0...6).contains(decimals ?? 0) && (1...120).contains(changesPerSecond ?? 1)
      && limits?.isPossible != false
  }
}
