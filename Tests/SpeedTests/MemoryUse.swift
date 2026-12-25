// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Darwin
import Testing

/// `MemoryUse` tells how much memory the tests use.
///
/// ## Purpose
///
/// Something that is lost in every frame cannot be seen in any picture, but it adds up during a
/// long export.
enum MemoryUse {
  /// `megabytes` is the memory of the whole process, also on the graphics processor.
  ///
  /// `Double`. The same number that Activity Monitor shows.
  ///
  /// - Throws: `any Error`. If the system does not tell it.
  static var megabytes: Double {
    get throws {
      var details = task_vm_info_data_t()
      let size = MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
      var count = mach_msg_type_number_t(size)
      let result = withUnsafeMutablePointer(to: &details) { place in
        unsafe place.withMemoryRebound(to: integer_t.self, capacity: size) { numbers in
          unsafe task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), numbers, &count)
        }
      }
      try #require(result == KERN_SUCCESS)
      return Double(details.phys_footprint) / 1_048_576
    }
  }
}
