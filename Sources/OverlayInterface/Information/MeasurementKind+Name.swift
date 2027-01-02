// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Telemetry

extension MeasurementKind {
  /// `name` is what the user calls this kind of measurement.
  ///
  /// `LocalizedStringResource`. Such as "Speed".
  var name: LocalizedStringResource {
    switch self {
    case .place: .measuredPlace
    case .height: .measuredHeight
    case .ellipsoidHeight: .measuredEllipsoidHeight
    case .groundSpeed: .measuredGroundSpeed
    case .spaceSpeed: .measuredSpaceSpeed
    case .satelliteTime: .measuredSatelliteTime
    case .satelliteFix: .measuredSatelliteFix
    case .dilution: .measuredDilution
    case .acceleration: .measuredAcceleration
    case .rotation: .measuredRotation
    case .gravity: .measuredGravity
    case .cameraOrientation: .measuredCameraOrientation
    case .pictureOrientation: .measuredPictureOrientation
    case .sensorTemperature: .measuredSensorTemperature
    case .exposureTime: .measuredExposureTime
    case .sensitivity: .measuredSensitivity
    case .colorTemperature: .measuredColorTemperature
    case .colorGains: .measuredColorGains
    case .brightness: .measuredBrightness
    case .evenness: .measuredEvenness
    case .faces: .measuredFaces
    case .scenes: .measuredScenes
    case .hues: .measuredHues
    case .soundLevel: .measuredSoundLevel
    case .soundPeak: .measuredSoundPeak
    case .windFilter: .measuredWindFilter
    case .windNoise: .measuredWindNoise
    case .wetMicrophone: .measuredWetMicrophone
    }
  }
}
