// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Metal
public import QuartzCore

/// `GraphicsProcessor` is the part of the Mac that draws, ready for use.
///
/// ## Purpose
///
/// The programs that run on it are prepared in advance. This takes some hundredths of a second for
/// the first time, and less than a thousandth after that, because macOS keeps them. So each window
/// can have one of its own.
public struct GraphicsProcessor: Sendable {
  /// `device` creates everything that the graphics processor needs.
  ///
  /// `any MTLDevice`. The one that macOS prefers.
  let device: any MTLDevice

  /// `queue` takes the work.
  ///
  /// `any MTL4CommandQueue`. Can be used by several threads at the same time.
  let queue: any MTL4CommandQueue

  /// `shapes` is the program for ``DrawingProgram/shapes``.
  ///
  /// `any MTLRenderPipelineState`. Ready to run.
  private let shapes: any MTLRenderPipelineState

  /// `outlines` is the program for ``DrawingProgram/outlines``.
  ///
  /// `any MTLRenderPipelineState`. Ready to run.
  private let outlines: any MTLRenderPipelineState

  /// `images` is the program for ``DrawingProgram/images``.
  ///
  /// `any MTLRenderPipelineState`. Ready to run.
  private let images: any MTLRenderPipelineState

  /// `layers` is the program for ``DrawingProgram/layers``.
  ///
  /// `any MTLRenderPipelineState`. Ready to run.
  private let layers: any MTLRenderPipelineState

  /// `encoding` is the program for ``DrawingProgram/encoding``.
  ///
  /// `any MTLRenderPipelineState`. Ready to run.
  private let encoding: any MTLRenderPipelineState

  /// `video` is the program for ``DrawingProgram/video``.
  ///
  /// `any MTLRenderPipelineState`. Ready to run.
  private let video: any MTLRenderPipelineState

  /// `checks` is the program for ``DrawingProgram/checks``.
  ///
  /// `any MTLRenderPipelineState`. Ready to run.
  private let checks: any MTLRenderPipelineState

  /// `init()` finds the graphics processor and prepares all programs at the same time.
  ///
  /// - Throws: `RenderingError`. If the app cannot draw on this device.
  public init() async throws(RenderingError) {
    guard let device = MTLCreateSystemDefaultDevice(), device.supportsFamily(.metal4),
      let queue = device.makeMTL4CommandQueue()
    else { throw .noGraphicsProcessor }
    self.device = device
    self.queue = queue
    do {
      let library = try DrawingProgram.library(on: device)
      let compiler = try device.makeCompiler(descriptor: MTL4CompilerDescriptor())
      async let shapes = Self.prepare(.shapes, from: library, with: compiler)
      async let outlines = Self.prepare(.outlines, from: library, with: compiler)
      async let images = Self.prepare(.images, from: library, with: compiler)
      async let layers = Self.prepare(.layers, from: library, with: compiler)
      async let encoding = Self.prepare(.encoding, from: library, with: compiler)
      async let video = Self.prepare(.video, from: library, with: compiler)
      async let checks = Self.prepare(.checks, from: library, with: compiler)
      (self.shapes, self.outlines) = (try await shapes, try await outlines)
      (self.images, self.layers) = (try await images, try await layers)
      (self.encoding, self.video) = (try await encoding, try await video)
      self.checks = try await checks
    } catch {
      throw .missingPrograms
    }
  }

  /// `makeLayer()` creates a place on the screen for pictures.
  ///
  /// Its pictures hold light, like all others. macOS turns this into the colors of the screen.
  ///
  /// - Returns: `CAMetalLayer`. It has no size yet.
  public func makeLayer() -> CAMetalLayer {
    let layer = CAMetalLayer()
    layer.device = device
    layer.pixelFormat = FrameSlot.pixelFormat
    layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
    layer.isOpaque = true
    return layer
  }

  /// `state(for:)` returns a program that is ready to run.
  ///
  /// - Parameter program: `DrawingProgram`. Which one.
  /// - Returns: `any MTLRenderPipelineState`. The prepared program.
  func state(for program: DrawingProgram) -> any MTLRenderPipelineState {
    switch program {
    case .shapes: shapes
    case .outlines: outlines
    case .images: images
    case .layers: layers
    case .encoding: encoding
    case .video: video
    case .checks: checks
    }
  }

  /// `picture(width:height:storage:)` creates a picture that can be drawn into.
  ///
  /// - Parameters:
  ///   - width: `Int`. In pixels.
  ///   - height: `Int`. In pixels.
  ///   - storage: `MTLStorageMode`. Where the picture is kept, and who can read it.
  /// - Returns: `any MTLTexture`. A picture in the format of ``FrameSlot/pixelFormat``.
  /// - Throws: `RenderingError`. If there is not enough memory.
  func picture(
    width: Int, height: Int, storage: MTLStorageMode
  ) throws(RenderingError) -> any MTLTexture {
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: FrameSlot.pixelFormat, width: width, height: height, mipmapped: false)
    descriptor.storageMode = storage
    descriptor.usage = .renderTarget
    guard let picture = device.makeTexture(descriptor: descriptor) else { throw .outOfMemory }
    return picture
  }

  /// `prepare(_:from:with:)` translates a program for this graphics processor.
  ///
  /// macOS keeps the result, so this only takes time when the app is started for the first time.
  ///
  /// - Parameters:
  ///   - program: `DrawingProgram`. Which one.
  ///   - library: `any MTLLibrary`. Where its functions are.
  ///   - compiler: `any MTL4Compiler`. Does the translation.
  /// - Returns: `any MTLRenderPipelineState`. The prepared program.
  /// - Throws: `any Error`. If the program does not fit this graphics processor.
  private static func prepare(
    _ program: DrawingProgram, from library: any MTLLibrary, with compiler: any MTL4Compiler
  ) async throws -> any MTLRenderPipelineState {
    try await compiler.makeRenderPipelineState(descriptor: program.descriptor(from: library))
  }
}
