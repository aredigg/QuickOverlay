// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Metal

/// `DrawingProgram` is one of the programs that run on the graphics processor.
///
/// ## Purpose
///
/// Connects the names in Swift with those in the files with Metal code.
enum DrawingProgram {
  /// `shapes` draws the simple shapes.
  case shapes

  /// `outlines` draws letters and free shapes.
  case outlines

  /// `images` draws images with their own colors.
  case images

  /// `layers` puts a layer onto the one below it, and empties it for the next use.
  case layers

  /// `encoding` turns the finished picture into the numbers of a file.
  case encoding

  /// `video` fills the picture with a video.
  case video

  /// `checks` fills the picture with gray squares.
  case checks

  /// `vertexFunction` finds out where an element is.
  ///
  /// `String`. The name of the function in Metal.
  private var vertexFunction: String {
    switch self {
    case .shapes, .outlines, .images: "shapeVertex"
    case .layers, .encoding, .video, .checks: "layerVertex"
    }
  }

  /// `fragmentFunction` calculates the color of a pixel.
  ///
  /// `String`. The name of the function in Metal.
  private var fragmentFunction: String {
    switch self {
    case .shapes: "shapeFragment"
    case .outlines: "outlineFragment"
    case .images: "imageFragment"
    case .layers: "layerFragment"
    case .encoding: "encodingFragment"
    case .video: "videoFragment"
    case .checks: "checksFragment"
    }
  }

  /// `library(on:)` loads the functions that belong to this module.
  ///
  /// - Parameter device: `any MTLDevice`. The graphics processor.
  /// - Returns: `any MTLLibrary`. All functions in the files with Metal code.
  /// - Throws: `any Error`. If the file with the functions is missing or damaged.
  static func library(on device: any MTLDevice) throws -> any MTLLibrary {
    try device.makeDefaultLibrary(bundle: #bundle)
  }

  /// `descriptor(from:)` describes the program for the compiler.
  ///
  /// Shapes and images are mixed with what is below them, and a video or the gray squares replace
  /// it. The other programs read one layer and change another, so they need no help with that.
  ///
  /// - Parameter library: `any MTLLibrary`. Where its functions are.
  /// - Returns: `MTL4RenderPipelineDescriptor`. Works on any layer. Which one is decided while
  ///   drawing.
  func descriptor(from library: any MTLLibrary) -> MTL4RenderPipelineDescriptor {
    let descriptor = MTL4RenderPipelineDescriptor()
    let functions = [vertexFunction, fragmentFunction].map { name in
      let function = MTL4LibraryFunctionDescriptor()
      function.name = name
      function.library = library
      return function
    }
    descriptor.vertexFunctionDescriptor = functions[0]
    descriptor.fragmentFunctionDescriptor = functions[1]
    descriptor.colorAttachmentMappingState = .inherited
    let color = descriptor.colorAttachments[0]
    color?.pixelFormat = FrameSlot.pixelFormat
    switch self {
    case .shapes, .outlines, .images:
      color?.blendingState = .enabled
      color?.destinationRGBBlendFactor = .oneMinusSourceAlpha
      color?.destinationAlphaBlendFactor = .oneMinusSourceAlpha
    case .layers, .encoding:
      descriptor.colorAttachments[1].pixelFormat = FrameSlot.pixelFormat
    case .video, .checks: break
    }
    return descriptor
  }
}
