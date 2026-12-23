// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import OverlayFoundation
import Testing

/// `MeasurementUnitTests` guards that values from files are stored correctly.
@Suite struct MeasurementUnitTests {
  /// `valuesSurviveStorage(_:)` fails if a value from a file is shown as another value.
  ///
  /// - Parameter unit: `MeasurementUnit`. The unit in the file and on the screen.
  @Test(arguments: MeasurementUnit.allCases)
  func valuesSurviveStorage(_ unit: MeasurementUnit) {
    let wrong = [0.1, 1, 36.6, 89].filter { value in
      let shown = unit.value(fromStandard: unit.standardValue(from: value))
      return abs(shown - value) > value * 1e-12
    }
    #expect(wrong.isEmpty)
  }

  /// `everyUnitCanBeChosen()` fails if a unit is added but no quantity offers it.
  @Test func everyUnitCanBeChosen() {
    #expect(Set(Quantity.allCases.flatMap(\.units)) == Set(MeasurementUnit.allCases))
  }

  /// `standingStillHasNoPace()` fails if a stop is shown as a very quick pace.
  @Test func standingStillHasNoPace() {
    #expect(MeasurementUnit.minutesPerKilometer.value(fromStandard: 0) == .infinity)
  }
}
