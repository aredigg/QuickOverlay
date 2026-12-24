// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation

extension Coordinate {
  /// `init(iso6709:)` reads a place such as `+59.9139+010.7522/`.
  ///
  /// The result is `nil` if the text is anything else than one place on Earth.
  ///
  /// - Parameter text: `String`. The form that video files use, defined by ISO 6709. An altitude
  ///   and the name of the coordinate system can follow. Both are ignored.
  init?(iso6709 text: String) {
    let form = /([+-][0-9.]+)([+-][0-9.]+)(?:[+-][0-9.]+)?(?:CRS[^\/]*)?\/?/
    guard let parts = text.wholeMatch(of: form)?.output, let latitude = Self.degrees(parts.1),
      let longitude = Self.degrees(parts.2)
    else { return nil }
    self.init(latitude: latitude, longitude: longitude)
  }

  /// `degrees(_:)` reads one of the two angles.
  ///
  /// - Parameter text: `Substring`. A sign and a number. Up to three digits before the point are
  ///   degrees. If there are more, the last two of them are minutes, and if there are more than
  ///   five, seconds follow after the minutes.
  /// - Returns: `Double?`. In degrees. `nil` if this is not a number, if it has too many digits, or
  ///   if there are 60 minutes or seconds.
  private static func degrees(_ text: Substring) -> Double? {
    let digits = text.dropFirst().prefix { $0 != "." }.count
    guard digits <= 7, var number = Double(text.dropFirst()) else { return nil }
    var rest = 0.0
    for _ in stride(from: 4, through: digits, by: 2) {
      let part = number.truncatingRemainder(dividingBy: 100)
      guard part < 60 else { return nil }
      rest = (part + rest) / 60
      number = (number / 100).rounded(.down)
    }
    return (number + rest) * (text.first == "-" ? -1 : 1)
  }
}
