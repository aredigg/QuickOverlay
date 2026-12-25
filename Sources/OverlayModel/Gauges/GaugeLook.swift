// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `GaugeLook` holds the colors of a gauge.
///
/// ## Purpose
///
/// All gauges of an overlay should belong together, whatever their style. They take their colors
/// from here, so one change is seen everywhere.
public struct GaugeLook: Sendable, Hashable {
  /// `standard` is the look that gauges have from the start.
  ///
  /// `GaugeLook`. White on almost black, with orange for everything that moves.
  public static let standard = GaugeLook(
    panel: DisplayColor(red: 0.02, green: 0.025, blue: 0.035, opacity: 0.9),
    text: .white,
    detail: DisplayColor(red: 0.86, green: 0.86, blue: 0.87),
    accent: DisplayColor(red: 1, green: 0.57, blue: 0.12),
    cornerRadius: 20)

  /// `panel` is behind everything else.
  ///
  /// `DisplayColor`. Lets a little of the video through, so that the gauge does not look pasted on.
  public let panel: DisplayColor

  /// `text` is for the value.
  ///
  /// `DisplayColor`. The color that is easiest to read on the panel.
  public let text: DisplayColor

  /// `detail` is for names, units, marks and their numbers.
  ///
  /// `DisplayColor`. A little quieter than the value.
  public let detail: DisplayColor

  /// `accent` is for what moves, and for icons.
  ///
  /// `DisplayColor`. The only strong color.
  public let accent: DisplayColor

  /// `cornerRadius` is how round the corners of panels are.
  ///
  /// `Double`. In units of 1/1080 of the picture's shorter side. Small panels have smaller corners.
  public let cornerRadius: Double

  /// `init(panel:text:detail:accent:cornerRadius:)` creates a look.
  ///
  /// - Parameters:
  ///   - panel: `DisplayColor`. The color behind everything else.
  ///   - text: `DisplayColor`. The color of the value.
  ///   - detail: `DisplayColor`. The color of names, units, marks and their numbers.
  ///   - accent: `DisplayColor`. The color of what moves, and of icons.
  ///   - cornerRadius: `Double`. How round the corners of panels are.
  public init(
    panel: DisplayColor, text: DisplayColor, detail: DisplayColor, accent: DisplayColor,
    cornerRadius: Double
  ) {
    self.panel = panel
    self.text = text
    self.detail = detail
    self.accent = accent
    self.cornerRadius = cornerRadius
  }
}
