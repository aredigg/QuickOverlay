// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import OverlayFoundation
import TestSupport
import Testing

/// `DistributionTests` guards the numbers that decide what is normal in a recording.
@Suite struct DistributionTests {
  /// `quantilesAreExact(count:)` fails if a median or a limit is taken from the wrong value.
  ///
  /// The values are small and large, positive and negative, and some are equal. The expected
  /// result is found by putting all of them in order.
  ///
  /// - Parameter count: `Int`. The number of values.
  /// - Throws: An error if the values are refused.
  @Test(arguments: [1, 2, 3, 10, 999, 5000])
  func quantilesAreExact(count: Int) throws {
    var generator = SeededGenerator(seed: UInt64(count))
    let values = (0..<count).map { _ in
      let size = pow(10, Double.random(in: -3...6, using: &generator))
      return (Double.random(in: -1...1, using: &generator) * size * 8).rounded() / 8
    }
    let ordered = values.sorted()
    let distribution = try #require(Distribution(values))
    let wrong = [0, 0.01, 0.25, 0.5, 0.9, 0.999, 1].filter { share in
      let place = share * Double(count - 1)
      let below = ordered[Int(place.rounded(.down))]
      let above = ordered[Int(place.rounded(.up))]
      let expected = below + (above - below) * (place - place.rounded(.down))
      return abs(distribution.quantile(share) - expected) > 1e-9
    }
    #expect(wrong.isEmpty)
    #expect(distribution.median == distribution.quantile(0.5))
  }

  /// `spreadMatchesOrdinaryNoise()` fails if the noise of a sensor is estimated too low or high.
  ///
  /// - Throws: An error if the values are refused.
  @Test func spreadMatchesOrdinaryNoise() throws {
    let distribution = try #require(Distribution(noise(count: 20_000)))
    #expect(abs(distribution.median - 50) < 0.1)
    #expect(abs(distribution.spread - 2) < 0.05)
  }

  /// `faultsHardlyChangeTheResult()` fails if a few impossible readings can hide what is normal.
  ///
  /// The ordinary average and standard deviation would be above ten million here.
  ///
  /// - Throws: An error if the values are refused.
  @Test func faultsHardlyChangeTheResult() throws {
    let values = noise(count: 1000).enumerated().map { $0.isMultiple(of: 5) ? 1e9 : $1 }
    let distribution = try #require(Distribution(values))
    #expect(abs(distribution.median - 50) < 1)
    #expect(abs(distribution.spread - 2) < 1)
  }

  /// `onlyNumbersCount(values:median:)` fails if missing readings change the result, or crash the
  /// app when there is nothing else.
  ///
  /// - Parameters:
  ///   - values: `[Double]`. Some of them are not numbers, or have no end.
  ///   - median: `Double?`. The median of the others. `nil` if there are no others.
  @Test(
    arguments: [
      ([], nil), ([.nan, .infinity, -.infinity], nil), ([.nan, 3, 1, .nan, 2, .infinity], 2),
      ([7], 7),
    ] as [([Double], Double?)])
  func onlyNumbersCount(values: [Double], median: Double?) {
    #expect(Distribution(values)?.median == median)
  }

  /// `noise(count:)` makes values like those of a sensor with ordinary noise.
  ///
  /// - Parameter count: `Int`. The number of values.
  /// - Returns: `[Double]`. Normally distributed around 50, with a standard deviation of 2.
  private func noise(count: Int) -> [Double] {
    var generator = SeededGenerator(seed: 6)
    return (0..<count).map { _ in
      let length = (-2 * log(Double.random(in: 0.0000001..<1, using: &generator))).squareRoot()
      return 50 + 2 * length * cos(Double.random(in: 0..<2 * .pi, using: &generator))
    }
  }
}
