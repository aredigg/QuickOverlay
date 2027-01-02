// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Telemetry

extension SettingKind {
  /// `name` is what the user calls this setting.
  ///
  /// `LocalizedStringResource`. Such as "White balance".
  var name: LocalizedStringResource {
    switch self {
    case .firmware: .settingFirmware
    case .fieldOfView: .settingFieldOfView
    case .viewAngle: .settingViewAngle
    case .digitalZoom: .settingDigitalZoom
    case .stabilization: .settingStabilization
    case .stabilizationMode: .settingStabilizationMode
    case .manualControl: .settingManualControl
    case .whiteBalance: .settingWhiteBalance
    case .colorProfile: .settingColorProfile
    case .sharpness: .settingSharpness
    case .exposureMode: .settingExposureMode
    case .exposureCorrection: .settingExposureCorrection
    case .lowestSensitivity: .settingLowestSensitivity
    case .highestSensitivity: .settingHighestSensitivity
    case .sound: .settingSound
    case .timeZone: .settingTimeZone
    }
  }
}
