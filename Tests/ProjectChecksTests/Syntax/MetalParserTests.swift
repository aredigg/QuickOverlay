// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing

@testable import ProjectChecks

/// `MetalParserTests` guards that no declaration in Metal code is missed or misread.
@Suite struct MetalParserTests {
  /// `everyKindIsFound()` fails if one sort of declaration in a Metal file is never checked.
  @Test func everyKindIsFound() {
    let code = """
      #include <metal_stdlib>
      using namespace metal;
      struct Corner {
        float4 position [[position]];
        half4 color [[flat]], other;
        float2 points[3];
        array<texture2d<half, access::read>, 8> pictures [[id(2)]];
        const device Corner *next;
        constant float &size;
        float width() const { return points[1].x - points[0].x; }
      };
      enum class Kind : uint { ring = 1, bar, last = (2 + 3) * 4 };
      enum Way { up };
      constant float limit = 0.5, half_limit = 0.25;
      constexpr sampler smooth(filter::linear, address::clamp_to_zero);
      constant bool isWide [[function_constant(0)]];
      constant float2 corners[4] = { float2(0, 0), float2(1, 0), float2(0, 1), float2(1, 1) };
      static inline float edge(float2 point) { float inner = 1; return inner; }
      """
    #expect(
      MetalParser.file(from: code).outline == """
        structure Corner
          property position -> float4
          property color -> half4
          property other -> half4
          property points -> float2[3]
          property pictures -> array<texture2d<half, access::read>, 8>
          property next -> const device Corner *
          property size -> constant float &
          function width() -> float
        enumeration Kind : uint
          enumerationCase ring
          enumerationCase bar
          enumerationCase last
        enumeration Way
          enumerationCase up
        property limit -> float
        property half_limit -> float
        property smooth -> sampler
        property isWide -> bool
        property corners -> float2[4]
        function edge(_:) | point: float2 -> float
        """)
    #expect(MetalParser.file(from: code).unknownCode.isEmpty)
  }

  /// `signaturesAreExact()` fails if a parameter or a type in Metal code is cut off or invented.
  @Test func signaturesAreExact() {
    let code = """
      vertex Corner place(
        uint number [[vertex_id]], constant Shape *shapes [[buffer(0)]],
        device const float4 &size [[buffer(kind::first)]]
      ) { return {}; }
      [[early_fragment_tests]] fragment half4 paint(
        Corner corner [[stage_in]], array<texture2d<half>, 4> pictures [[texture(0)]]) { }
      [[kernel]] void count(uint2 place [[thread_position_in_grid]], threadgroup float *sums) { }
      float mixed(float a, thread float2x2 &b, float c = max(1.0, 2.0), float d[2]) { }
      metal::float3 none() { }
      static inline const device Shape *first(const device Shape *shapes) { return shapes; }
      """
    #expect(
      MetalParser.file(from: code).outline == """
        function place(_:_:_:) | number: uint | shapes: constant Shape * \
        | size: device const float4 & -> Corner
        function paint(_:_:) | corner: Corner | pictures: array<texture2d<half>, 4> -> half4
        function count(_:_:) | place: uint2 | sums: threadgroup float *
        function mixed(_:_:_:_:) | a: float | b: thread float2x2 & | c: float | d: float[2] -> float
        function none() -> metal::float3
        function first(_:) | shapes: const device Shape * -> const device Shape *
        """)
    #expect(MetalParser.file(from: code).unknownCode.isEmpty)
  }

  /// `unknownCodeIsReported(_:)` fails if code that the checks cannot read passes in silence.
  ///
  /// - Parameter code: `String`. One line that our Metal code does not use.
  @Test(arguments: [
    "#define SIZE 4", "#if SIZE", "using Number = float;", "using namespace other;",
    "template <typename T> T twice(T value) { return value + value; }",
    "typedef float Number;", "float first(float value);", "float loose(float) { return 1; }",
    "struct { float size; } unnamed;", "= 4;",
  ])
  func unknownCodeIsReported(_ code: String) {
    let file = MetalParser.file(from: "constant int a = 1;\n\(code)\nconstant int b = 2;")
    #expect(file.unknownCode.map(\.line) == [2])
    #expect(file.declarations.map(\.name).last == "b")
  }

  /// `includedFilesAreKnown()` fails if Metal code can bring in other code unnoticed.
  @Test func includedFilesAreKnown() {
    let code = """
      #pragma once
      #include <metal_stdlib>
      #include "Shapes.h"
      constant int a = 1;
      """
    let file = MetalParser.file(from: code)
    #expect(file.imports.map(\.module) == ["metal_stdlib", "Shapes.h"])
    #expect(file.imports.map(\.position.line) == [2, 3] && file.unknownCode.isEmpty)
  }

  /// `documentationStaysWithItsDeclaration()` fails if documentation is lost, or if it also counts
  /// for something further away.
  @Test func documentationStaysWithItsDeclaration() {
    let code = """
      /// A shape.
      struct Shape {
        /// The size.
        float width, height;
        /// Behind an empty line.

        float depth;
      };
      /// A kind.
      enum class Kind : uint {
        /// A ring.
        ring = 1,
        bar,
        /// The last.
        needle
      };
      /// Paints.
      [[early_fragment_tests]]
      fragment half4 paint() { return 0; }
      """
    let file = MetalParser.file(from: code)
    #expect(
      file.declarations.map(\.documentation) == [[" A shape."], [" A kind."], [" Paints."]])
    let members = file.declarations.prefix(2).map { $0.members.map(\.documentation) }
    #expect(members == [[[" The size."], [], []], [[" A ring."], [], [" The last."]]])
    #expect(file.looseComments.map(\.position.line) == [5])
  }
}
