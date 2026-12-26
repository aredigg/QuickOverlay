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

  /// `unknownVideo` means that a video stores its pictures in a way that the app does not know.
  case unknownVideo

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
        problem: .noGraphicsProcessorProblem, reason: .noGraphicsProcessorReason,
        advice: .noGraphicsProcessorAdvice)
    case .missingPrograms:
      ErrorExplanation(
        problem: .missingProgramsProblem, reason: .missingProgramsReason,
        advice: .missingProgramsAdvice)
    case .outOfMemory:
      ErrorExplanation(
        problem: .outOfMemoryProblem, reason: .outOfMemoryReason, advice: .outOfMemoryAdvice)
    case .interrupted:
      ErrorExplanation(
        problem: .pictureInterruptedProblem, reason: .pictureInterruptedReason,
        advice: .pictureInterruptedAdvice)
    case .unknownVideo:
      ErrorExplanation(
        problem: .unknownVideoProblem, reason: .unknownVideoReason, advice: .unknownVideoAdvice)
    }
  }
}
