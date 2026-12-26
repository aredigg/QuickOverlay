// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Metal
import OverlayModel
import Testing

@testable import OverlayRendering

/// `DrawingProgramTests` guards what Swift and Metal must agree on, and no compiler checks.
@Suite struct DrawingProgramTests {
  /// `members(of:in:)` asks Metal how a structure is laid out in memory.
  ///
  /// - Parameters:
  ///   - name: `String`. The name of the parameter with the structure.
  ///   - program: `DrawingProgram`. A program that uses it.
  /// - Returns: `(offsets: [String: Int], size: Int)`. Where each member begins, and how many bytes
  ///   the whole structure has. Members of a structure inside of it follow after a dot.
  /// - Throws: `any Error`. If the program cannot be prepared, or does not use the structure.
  private func members(
    of name: String, in program: DrawingProgram
  ) async throws -> (offsets: [String: Int], size: Int) {
    let device = try #require(MTLCreateSystemDefaultDevice())
    let descriptor = program.descriptor(from: try DrawingProgram.library(on: device))
    let options = MTL4PipelineOptions()
    options.shaderReflection = [.bindingInfo, .bufferTypeInfo]
    descriptor.options = options
    let compiler = try device.makeCompiler(descriptor: MTL4CompilerDescriptor())
    let state = try await compiler.makeRenderPipelineState(descriptor: descriptor)
    let reflection = try #require(state.reflection)
    let bindings = reflection.vertexBindings + reflection.fragmentBindings
    let binding = try #require(bindings.first { $0.name == name } as? any MTLBufferBinding)
    let structure = try #require(binding.bufferStructType)
    var offsets: [String: Int] = [:]
    for member in structure.members {
      offsets[member.name] = member.offset
      for part in member.structType()?.members ?? [] {
        offsets[member.name + "." + part.name] = member.offset + part.offset
      }
    }
    return (offsets, binding.bufferDataSize)
  }

  /// `elementsLookTheSameInMetal()` fails if a member is added, moved or changed only in Swift or
  /// only in Metal, which would mix up all numbers after it.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func elementsLookTheSameInMetal() async throws {
    let metal = try await members(of: "elements", in: .shapes)
    let swift = [
      "origin": MemoryLayout<DrawnElement>.offset(of: \.origin),
      "direction": MemoryLayout<DrawnElement>.offset(of: \.direction),
      "area": MemoryLayout<DrawnElement>.offset(of: \.area),
      "color": MemoryLayout<DrawnElement>.offset(of: \.color),
      "numbers": MemoryLayout<DrawnElement>.offset(of: \.numbers),
      "kind": MemoryLayout<DrawnElement>.offset(of: \.kind),
      "cells": MemoryLayout<DrawnElement>.offset(of: \.cells),
      "image": MemoryLayout<DrawnElement>.offset(of: \.image),
    ]
    #expect(metal.offsets == swift)
    #expect(metal.size == MemoryLayout<DrawnElement>.stride)
  }

  /// `canvasLooksTheSameInMetal()` fails if what is known about the picture is stored in another
  /// way in Swift than in Metal.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func canvasLooksTheSameInMetal() async throws {
    let metal = try await members(of: "canvas", in: .shapes)
    let swift = [
      "colors": MemoryLayout<FrameSlot.Canvas>.offset(of: \.colors),
      "size": MemoryLayout<FrameSlot.Canvas>.offset(of: \.size),
      "isStraight": MemoryLayout<FrameSlot.Canvas>.offset(of: \.isStraight),
    ]
    #expect(metal.offsets == swift)
    #expect(metal.size == MemoryLayout<FrameSlot.Canvas>.stride)
  }

  /// `footageLooksTheSameInMetal()` fails if what is known about a video is stored in another way
  /// in Swift than in Metal.
  ///
  /// - Throws: `any Error`. If this Mac cannot draw.
  @Test func footageLooksTheSameInMetal() async throws {
    let metal = try await members(of: "footage", in: .video)
    let swift = [
      "mixture": MemoryLayout<Footage>.offset(of: \.mixture),
      "colors": MemoryLayout<Footage>.offset(of: \.colors),
      "curve": MemoryLayout<Footage>.offset(of: \.curve),
      "curve.power": MemoryLayout<Footage>.offset(of: \.curve.power),
      "curve.factor": MemoryLayout<Footage>.offset(of: \.curve.factor),
      "curve.addend": MemoryLayout<Footage>.offset(of: \.curve.addend),
      "curve.slope": MemoryLayout<Footage>.offset(of: \.curve.slope),
      "curve.limit": MemoryLayout<Footage>.offset(of: \.curve.limit),
      "start": MemoryLayout<Footage>.offset(of: \.start),
      "right": MemoryLayout<Footage>.offset(of: \.right),
      "down": MemoryLayout<Footage>.offset(of: \.down),
      "low": MemoryLayout<Footage>.offset(of: \.low),
      "high": MemoryLayout<Footage>.offset(of: \.high),
      "share": MemoryLayout<Footage>.offset(of: \.share),
      "shift": MemoryLayout<Footage>.offset(of: \.shift),
    ]
    #expect(metal.offsets == swift)
    #expect(metal.size == MemoryLayout<Footage>.stride)
  }

  /// `errorsAreTranslated()` fails if the user is told to try again when memory is missing, or to
  /// close other apps when it is not.
  @Test func errorsAreTranslated() {
    let (memory, domain) = (MTL4CommandQueueError.outOfMemory, MTL4CommandQueueErrorDomain)
    let timeout = MTL4CommandQueueError.timeout
    #expect(RenderingError(NSError(domain: domain, code: memory.rawValue)) == .outOfMemory)
    #expect(RenderingError(NSError(domain: domain, code: timeout.rawValue)) == .interrupted)
    #expect(RenderingError(NSError(domain: "other", code: memory.rawValue)) == .interrupted)
  }
}
