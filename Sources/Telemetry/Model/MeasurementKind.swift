// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `MeasurementKind` tells what was measured, no matter by which device.
///
/// ## Purpose
///
/// Every maker has other names for the same thing. Items and exports only know these ones, so they
/// work with every device.
public enum MeasurementKind: String, Sendable, CaseIterable {
  /// `place` is the latitude and longitude.
  case place

  /// `height` is the height above sea level.
  case height

  /// `ellipsoidHeight` is the height above the simple shape that satellite systems use for the
  /// Earth.
  ///
  /// It differs from the height above sea level by up to 100 meters.
  case ellipsoidHeight

  /// `groundSpeed` is the speed along the ground, without climbing and falling.
  case groundSpeed

  /// `spaceSpeed` is the speed in all three directions.
  case spaceSpeed

  /// `satelliteTime` is the date and time of day from the satellites.
  case satelliteTime

  /// `satelliteFix` tells if the receiver knew its place.
  case satelliteFix

  /// `dilution` tells how badly the satellites are spread over the sky.
  ///
  /// A place is more uncertain by this factor. 1 is ideal, and everything above 5 is bad. Often
  /// called DOP.
  case dilution

  /// `acceleration` is what a person in the place of the camera would feel.
  ///
  /// Points up with the strength of gravity while nothing moves. The three numbers are up, right
  /// and forward, as seen from behind the camera.
  case acceleration

  /// `rotation` is how fast the camera turns.
  ///
  /// The three numbers are the turns around the axes that point up, right and forward.
  case rotation

  /// `gravity` is the direction away from the ground, as seen from the camera.
  ///
  /// The three numbers are up, right and forward. The direction always has length 1.
  case gravity

  /// `cameraOrientation` is how the camera has turned since the recording started.
  ///
  /// The axes are up, right and forward at the start.
  case cameraOrientation

  /// `pictureOrientation` is how the picture is turned against the camera.
  ///
  /// This is what the stabilization does. The axes are up, right and forward of the camera.
  case pictureOrientation

  /// `sensorTemperature` is how warm the motion sensor is. The camera is about as warm inside.
  case sensorTemperature

  /// `exposureTime` is how long each picture was exposed.
  case exposureTime

  /// `sensitivity` is how much the camera amplifies the light, as an ISO number.
  case sensitivity

  /// `colorTemperature` is the color of the light that the camera takes for white.
  case colorTemperature

  /// `colorGains` tells how much the camera amplifies red, green and blue.
  case colorGains

  /// `brightness` is the average brightness of the picture, from black to white.
  case brightness

  /// `evenness` tells how even the picture is. The largest value is a single color.
  case evenness

  /// `faces` are the faces in the picture.
  case faces

  /// `scenes` tells what the camera takes the surroundings for.
  case scenes

  /// `hues` are the most frequent colors in the picture.
  case hues

  /// `soundLevel` is the average sound level. 0 is the loudest that can be recorded.
  case soundLevel

  /// `soundPeak` is the highest sound level. 0 is the loudest that can be recorded.
  case soundPeak

  /// `windFilter` tells if the camera filters out the noise of the wind.
  case windFilter

  /// `windNoise` tells how strong the noise of the wind is.
  case windNoise

  /// `wetMicrophone` tells if a microphone is wet.
  case wetMicrophone

  /// `quantity` tells in which units the readings can be shown.
  ///
  /// `Quantity?`. `nil` for everything that is not measured in numbers, such as places and faces.
  public var quantity: Quantity? {
    switch self {
    case .height, .ellipsoidHeight: .height
    case .groundSpeed, .spaceSpeed: .speed
    case .acceleration: .acceleration
    case .rotation: .rotationSpeed
    case .sensorTemperature: .temperature
    case .exposureTime: .exposureTime
    case .colorTemperature: .colorTemperature
    case .brightness, .evenness, .windNoise: .share
    case .soundLevel, .soundPeak: .soundLevel
    case .dilution, .sensitivity, .gravity, .colorGains: .number
    case .place, .satelliteTime, .satelliteFix, .cameraOrientation, .pictureOrientation, .faces,
      .scenes, .hues, .windFilter, .wetMicrophone:
      nil
    }
  }
}
