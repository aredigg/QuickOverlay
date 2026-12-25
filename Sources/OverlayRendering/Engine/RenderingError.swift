// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Metal
public import OverlayFoundation

/// `RenderingError` tells why a picture cannot be drawn.
///
/// ## Purpose
///
/// Keeps apart what the user can do something about, so that a message can say what to do.
public enum RenderingError: ExplainedError, Equatable {
  /// `noGraphicsProcessor` means that there is no graphics processor that the app can use.
  case noGraphicsProcessor

  /// `missingPrograms` means that a part of the app is missing or damaged.
  case missingPrograms

  /// `outOfMemory` means that there is not enough memory for the picture.
  case outOfMemory

  /// `interrupted` means that the system stopped the work before the picture was complete.
  case interrupted

  /// `init(_:)` translates what the graphics processor reports.
  ///
  /// - Parameter error: `any Error`. The error that Metal hands over with a finished picture.
  init(_ error: any Error) {
    let error = error as NSError
    let isMemory = error.code == MTL4CommandQueueError.outOfMemory.rawValue
    self = isMemory && error.domain == MTL4CommandQueueErrorDomain ? .outOfMemory : .interrupted
  }

  /// `explanation` is the message for the user.
  ///
  /// `ErrorExplanation?`. Never `nil`.
  public var explanation: ErrorExplanation? {
    switch self {
    case .noGraphicsProcessor:
      ErrorExplanation(
        problem: "The overlay cannot be drawn here.",
        reason:
          "QuickOverlay needs a graphics processor with Metal 4. Virtual machines often do not have one.",
        advice: "Use the app directly on a Mac with an Apple chip.", bundle: #bundle)
    case .missingPrograms:
      ErrorExplanation(
        problem: "A part of QuickOverlay is missing.",
        reason:
          "The programs for the graphics processor cannot be loaded. The app was probably not copied completely.",
        advice: "Delete the app, and install it again. Your projects are not changed by this.",
        bundle: #bundle)
    case .outOfMemory:
      ErrorExplanation(
        problem: "There is not enough memory to draw the picture.",
        reason: "The picture is very large, or other apps use most of the memory.",
        advice: "Close apps that you do not need, or choose a smaller picture.", bundle: #bundle)
    case .interrupted:
      ErrorExplanation(
        problem: "The picture was not finished.",
        reason:
          "The graphics processor was stopped by the system. This can happen when it is very busy.",
        advice: "Try again. If this happens often, restart the Mac.", bundle: #bundle)
    }
  }
}
