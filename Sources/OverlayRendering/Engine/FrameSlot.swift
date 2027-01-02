// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Metal
import OverlayModel
import simd

/// `FrameSlot` holds what one frame needs while it is drawn.
///
/// ## Purpose
///
/// The app prepares the next frame while the graphics processor still draws the last one. Each has
/// a slot of its own, so they never touch the same memory.
final class FrameSlot {
  /// `Canvas` tells the programs how large the picture is, and which numbers it holds.
  ///
  /// ## Purpose
  ///
  /// The same structure is written in Metal's language in `Element.h`. A test compares both.
  struct Canvas {
    /// `colors` turns light in the colors of sRGB into light in the colors of the picture.
    ///
    /// `simd_float3x3`. Changes nothing if the picture holds light.
    let colors: simd_float3x3

    /// `size` is the width and the height.
    ///
    /// `SIMD2<Float>`. In pixels.
    let size: SIMD2<Float>

    /// `isStraight` tells if the opacity is left out of the colors.
    ///
    /// `UInt32`. 0 or 1. Metal and Swift store it in the same way.
    let isStraight: UInt32

    /// `init(of:)` describes a picture.
    ///
    /// - Parameter frame: `Frame`. The picture that is drawn.
    init(of frame: Frame) {
      var (space, transparency) = (DisplayColor.Space.sRGB, PictureEncoding.Transparency.straight)
      if case .encoded(let chosen, let kind) = frame.encoding {
        (space, transparency) = (chosen, kind)
      }
      let (red, green, blue) = space.toSRGB.inverse.columns
      colors = simd_float3x3(SIMD3<Float>(red), SIMD3<Float>(green), SIMD3<Float>(blue))
      size = SIMD2(Float(frame.size.width), Float(frame.size.height))
      isStraight = transparency == .straight ? 1 : 0
    }
  }

  /// `Table` holds the numbers under which the programs find their data.
  ///
  /// ## Purpose
  ///
  /// The files with Metal code use the same numbers.
  private enum Table: Int {
    /// `canvas` is the size of the picture.
    case canvas = 0

    /// `elements` is what to draw.
    case elements = 1

    /// `footage` is where the video is, and what its numbers mean.
    case footage = 2
  }

  /// `pixelFormat` is how colors are stored while they are mixed.
  ///
  /// `MTLPixelFormat`. Four numbers of 16 bits, which can also be below 0 and above 1.
  static let pixelFormat = MTLPixelFormat.rgba16Float

  /// `processor` does the work.
  ///
  /// `GraphicsProcessor`. Shared with all other slots.
  private let processor: GraphicsProcessor

  /// `allocator` owns the memory for the commands.
  ///
  /// `any MTL4CommandAllocator`. Emptied before each frame.
  private let allocator: any MTL4CommandAllocator

  /// `commands` is what the graphics processor is told to do.
  ///
  /// `any MTL4CommandBuffer`. Written again for each frame.
  let commands: any MTL4CommandBuffer

  /// `table` tells the programs where their data is.
  ///
  /// `any MTL4ArgumentTable`. The numbers are those in ``Table``.
  private let table: any MTL4ArgumentTable

  /// `residency` names all memory that must stay in place while the frame is drawn.
  ///
  /// `any MTLResidencySet`. Metal does not find that out by itself. It also holds on to the memory,
  /// so outlines and images stay until the graphics processor is done with them.
  private let residency: any MTLResidencySet

  /// `canvas` holds what the programs must know about the picture.
  ///
  /// `SharedValues<Canvas>`. Always one value.
  private var canvas: SharedValues<Canvas>

  /// `elements` holds what to draw.
  ///
  /// `SharedValues<DrawnElement>`. From back to front.
  private var elements: SharedValues<DrawnElement>

  /// `footage` holds what the programs must know about the video.
  ///
  /// `SharedValues<Footage>`. Always one value. It is not used if there is no video.
  private var footage: SharedValues<Footage>

  /// `video` is the picture of the video that is drawn.
  ///
  /// `VideoPicture?`. Held here so that the decoder does not use its memory again too early. `nil`
  /// if there is none, or if the frame is finished.
  private var video: VideoPicture?

  /// `layers` holds the pictures for groups that are faded or cut off.
  ///
  /// `[any MTLTexture]`. They exist only inside of the graphics processor and need no memory, so
  /// they are created for each frame. They are kept here until it is done with them.
  private var layers: [any MTLTexture] = []

  /// `init(on:)` prepares an empty slot.
  ///
  /// - Parameter processor: `GraphicsProcessor`. Does the work.
  /// - Throws: `RenderingError`. If there is not enough memory.
  init(on processor: GraphicsProcessor) throws(RenderingError) {
    let device = processor.device
    let bindings = MTL4ArgumentTableDescriptor()
    bindings.maxBufferBindCount = 3
    bindings.maxTextureBindCount = 2
    guard let allocator = device.makeCommandAllocator(), let commands = device.makeCommandBuffer(),
      let table = try? device.makeArgumentTable(descriptor: bindings),
      let residency = try? device.makeResidencySet(descriptor: MTLResidencySetDescriptor())
    else { throw .outOfMemory }
    self.processor = processor
    self.allocator = allocator
    self.commands = commands
    self.table = table
    self.residency = residency
    canvas = try SharedValues(on: device, count: 1)
    elements = try SharedValues(on: device, count: 256)
    footage = try SharedValues(on: device, count: 1)
  }

  /// `prepare(_:with:_:_:)` writes all commands for a frame.
  ///
  /// The last frame of this slot must be finished.
  ///
  /// - Parameters:
  ///   - frame: `Frame`. What to draw, and where.
  ///   - outlines: `inout OutlineStore`. Knows the cells of the outlines, or prepares them.
  ///   - images: `inout ImageStore`. Knows the images, or prepares them.
  ///   - surfaces: `inout SurfaceStore`. Knows the memory of the video, or prepares it.
  /// - Throws: `RenderingError`. If there is not enough memory.
  func prepare(
    _ frame: Frame, with outlines: inout OutlineStore, _ images: inout ImageStore,
    _ surfaces: inout SurfaceStore
  ) throws(RenderingError) {
    var drawn = frame.plan.elements
    var needed: [any MTLAllocation] = frame.residency == nil ? [frame.target] : []
    for used in frame.plan.outlines {
      let memory = try outlines.cells(of: used)
      drawn[used.element].cells = memory.gpuAddress
      needed.append(memory)
    }
    for used in frame.plan.images {
      let memory = try images.texture(of: used)
      drawn[used.element].image = memory.gpuResourceID._impl
      needed.append(memory)
    }
    if let video = frame.video {
      try footage.store([Footage(of: video, in: frame.size)])
      for (number, texture) in try surfaces.textures(of: video).enumerated() {
        table.setTexture(texture.gpuResourceID, index: number)
        needed.append(texture)
      }
    }
    video = frame.video
    try canvas.store([Canvas(of: frame)])
    try elements.store(drawn)
    table.setAddress(canvas.buffer.gpuAddress, index: Table.canvas.rawValue)
    table.setAddress(elements.buffer.gpuAddress, index: Table.elements.rawValue)
    table.setAddress(footage.buffer.gpuAddress, index: Table.footage.rawValue)
    residency.addAllocations(needed + [canvas.buffer, elements.buffer, footage.buffer])
    residency.commit()
    let lowest = frame.encoding == .light ? 0 : 1
    let pass = try pass(with: frame.plan.depth + lowest, into: frame.target)
    allocator.reset()
    commands.beginCommandBuffer(allocator: allocator)
    commands.useResidencySet(residency)
    if let screen = frame.residency { commands.useResidencySet(screen) }
    let encoder = commands.makeRenderCommandEncoder(descriptor: pass)
    if let encoder {
      encoder.setArgumentTable(table, stages: [.vertex, .fragment])
      switch frame.backdrop {
      case .nothing: break
      case .checks: fill(lowest, with: .checks, to: encoder)
      case .video: fill(lowest, with: .video, to: encoder)
      }
      write(frame.plan.steps, whole: PixelRegion(frame.size), onto: lowest, to: encoder)
      if lowest > 0 { mix(lowest, into: 0, with: .encoding, to: encoder) }
      encoder.endEncoding()
    }
    commands.endCommandBuffer()
    if encoder == nil { throw .outOfMemory }
  }

  /// `finish()` lets go of everything that was only needed for one frame.
  ///
  /// The graphics processor must be done with it. A video that is closed then takes up no memory
  /// here.
  func finish() {
    video = nil
    layers = []
    residency.removeAllAllocations()
    residency.commit()
  }

  /// `pass(with:into:)` describes the pictures that are used at the same time.
  ///
  /// - Parameters:
  ///   - depth: `Int`. How many layers are needed, including the lowest one if the picture must be
  ///     encoded.
  ///   - target: `any MTLTexture`. The picture to fill. It becomes number 0, and the layers follow.
  /// - Returns: `MTL4RenderPassDescriptor`. All of them are transparent at first.
  /// - Throws: `RenderingError`. If there is not enough memory.
  private func pass(
    with depth: Int, into target: any MTLTexture
  ) throws(RenderingError) -> MTL4RenderPassDescriptor {
    layers = try (0..<depth).map { _ throws(RenderingError) in
      try processor.picture(width: target.width, height: target.height, storage: .memoryless)
    }
    let pass = MTL4RenderPassDescriptor()
    pass.supportColorAttachmentMapping = true
    for (number, texture) in ([target] + layers).enumerated() {
      let picture = pass.colorAttachments[number]
      picture?.texture = texture
      picture?.loadAction = .clear
      picture?.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
      picture?.storeAction = number == 0 ? .store : .dontCare
    }
    return pass
  }

  /// `write(_:whole:onto:to:)` turns the steps of a plan into commands.
  ///
  /// - Parameters:
  ///   - steps: `[DrawingStep]`. What to do, in order.
  ///   - whole: `PixelRegion`. The whole picture.
  ///   - lowest: `Int`. The number of the picture that gets everything outside of groups.
  ///   - encoder: `any MTL4RenderCommandEncoder`. Takes the commands.
  private func write(
    _ steps: [DrawingStep], whole: PixelRegion, onto lowest: Int,
    to encoder: any MTL4RenderCommandEncoder
  ) {
    var regions = [whole]
    for step in steps {
      let level = lowest + regions.count - 1
      switch step {
      case .draw(let program, let elements):
        let pictures = MTLLogicalToPhysicalColorAttachmentMap()
        pictures[0] = level
        encoder.setColorAttachmentMap(pictures)
        encoder.setRenderPipelineState(processor.state(for: program))
        encoder.drawPrimitives(
          primitiveType: .triangleStrip, vertexStart: 0, vertexCount: 4,
          instanceCount: elements.count, baseInstance: elements.lowerBound)
      case .open(let region):
        regions.append(region)
        encoder.setScissorRect(region.rectangle)
      case .close(let element):
        mix(level, into: level - 1, with: .layers, element: element, to: encoder)
        regions.removeLast()
        encoder.setScissorRect(regions[regions.count - 1].rectangle)
      }
    }
  }

  /// `fill(_:with:to:)` lets a program replace everything in a picture.
  ///
  /// - Parameters:
  ///   - level: `Int`. The number of the picture.
  ///   - program: `DrawingProgram`. What is done with each pixel.
  ///   - encoder: `any MTL4RenderCommandEncoder`. Takes the commands.
  private func fill(
    _ level: Int, with program: DrawingProgram, to encoder: any MTL4RenderCommandEncoder
  ) {
    let pictures = MTLLogicalToPhysicalColorAttachmentMap()
    pictures[0] = level
    encoder.setColorAttachmentMap(pictures)
    encoder.setRenderPipelineState(processor.state(for: program))
    encoder.drawPrimitives(primitiveType: .triangle, vertexStart: 0, vertexCount: 3)
  }

  /// `mix(_:into:with:element:to:)` lets a program read one picture and change another.
  ///
  /// - Parameters:
  ///   - above: `Int`. The number of the picture that is read.
  ///   - below: `Int`. The number of the picture that is changed.
  ///   - program: `DrawingProgram`. What is done with each pixel.
  ///   - element: `Int`. The element that cuts off and fades the picture above, if the program
  ///     needs one.
  ///   - encoder: `any MTL4RenderCommandEncoder`. Takes the commands.
  private func mix(
    _ above: Int, into below: Int, with program: DrawingProgram, element: Int = 0,
    to encoder: any MTL4RenderCommandEncoder
  ) {
    let pictures = MTLLogicalToPhysicalColorAttachmentMap()
    pictures[0] = below
    pictures[1] = above
    encoder.setColorAttachmentMap(pictures)
    encoder.setRenderPipelineState(processor.state(for: program))
    encoder.drawPrimitives(
      primitiveType: .triangle, vertexStart: 0, vertexCount: 3, instanceCount: 1,
      baseInstance: element)
  }
}

/// This extension hands regions over to Metal.
extension PixelRegion {
  /// `rectangle` is the region in the form that Metal uses.
  ///
  /// `MTLScissorRect`. Metal stops the app if it is empty or partly outside of the picture.
  fileprivate var rectangle: MTLScissorRect {
    MTLScissorRect(x: left, y: top, width: right - left, height: bottom - top)
  }
}
