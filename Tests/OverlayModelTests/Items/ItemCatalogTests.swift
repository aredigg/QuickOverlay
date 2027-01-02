// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import OverlayModel

/// `ItemCatalogTests` guards that everything in the library can be found.
@Suite struct ItemCatalogTests {
  /// `everythingCanBeFound()` fails if a measurement is in no class, if an item is there twice, or
  /// if the same name stands twice where the user has to choose.
  @Test func everythingCanBeFound() {
    let fields = ItemClass.allCases.map(ItemCatalog.standard.templates)
    let all = fields.flatMap(\.self)
    #expect(Set(all.map(\.measure)) == Set(ItemMeasure.allCases) && Set(all).count == all.count)
    let classes = ItemClass.allCases.map { String(localized: $0.name) }
    #expect(Set(classes).count == 17)
    for field in fields {
      let measures = Set(field.map(\.measure))
      #expect(Set(measures.map { String(localized: $0.name) }).count == measures.count)
    }
  }

  /// `storedNamesStay()` fails if projects that were saved before can no longer be read, because
  /// somebody has changed a name.
  @Test func storedNamesStay() {
    #expect(
      ItemMeasure.allCases.map(\.rawValue) == [
        "speed", "speedInSpace", "height", "dilution", "forwardAcceleration", "sideAcceleration",
        "upAcceleration", "totalAcceleration", "rotation", "sensitivity", "exposureTime",
        "colorTemperature", "brightness", "soundLevel", "cameraTemperature",
      ])
    #expect(GaugeStyle.allCases.map(\.rawValue) == ["digits", "dial", "bar"])
  }
}
