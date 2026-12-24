// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

public import OverlayFoundation

/// `SettingKind` tells which setting of a camera it is, no matter by which maker.
///
/// ## Purpose
///
/// Settings do not change during a recording. They can be shown as text on the video, or in the
/// field with details.
public enum SettingKind: String, Sendable, CaseIterable {
  /// `firmware` is the version of the program inside the camera.
  case firmware

  /// `fieldOfView` is what the camera calls the shape of its picture, such as "Linear".
  case fieldOfView

  /// `viewAngle` is how much the camera sees from corner to corner.
  case viewAngle

  /// `digitalZoom` tells if only a part of the sensor was used.
  case digitalZoom

  /// `stabilization` tells if the camera steadied the picture.
  case stabilization

  /// `stabilizationMode` is what the camera calls the strength of it, such as "HS Boost".
  case stabilizationMode

  /// `manualControl` tells if the settings for experts were used. GoPro calls them Protune.
  case manualControl

  /// `whiteBalance` is the chosen color of white, such as "AUTO" or "5500K".
  case whiteBalance

  /// `colorProfile` is what the camera calls its colors, such as "FLAT".
  case colorProfile

  /// `sharpness` is how much the camera sharpened the picture.
  case sharpness

  /// `exposureMode` is the chosen exposure time, or "AUTO".
  case exposureMode

  /// `exposureCorrection` is how much brighter the picture was wanted.
  case exposureCorrection

  /// `lowestSensitivity` is the lowest ISO number that was allowed.
  case lowestSensitivity

  /// `highestSensitivity` is the highest ISO number that was allowed.
  case highestSensitivity

  /// `sound` is the way in which the sound was recorded, such as "WIND".
  case sound

  /// `timeZone` is how far the clock of the camera is ahead of UTC. In seconds.
  case timeZone

  /// `quantity` tells in which units the setting can be shown.
  ///
  /// `Quantity?`. `nil` for everything that is not a number, and for the time zone.
  public var quantity: Quantity? {
    switch self {
    case .viewAngle: .angle
    case .exposureCorrection: .exposureCorrection
    case .lowestSensitivity, .highestSensitivity: .number
    case .firmware, .fieldOfView, .digitalZoom, .stabilization, .stabilizationMode,
      .manualControl, .whiteBalance, .colorProfile, .sharpness, .exposureMode, .sound, .timeZone:
      nil
    }
  }
}
