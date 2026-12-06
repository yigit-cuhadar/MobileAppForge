/// The last [capacity] mono samples, oldest first; older ones are dropped
/// as new ones come.
public struct AudioRing {
  private var storage: [Float]
  private var next = 0
  private var filled = false

  public init(capacity: Int) {
    storage = Array(repeating: 0, count: capacity)
  }

  public mutating func append<C: Collection>(_ samples: C) where C.Element == Float {
    guard !storage.isEmpty else { return }
    for sample in samples.suffix(storage.count) {
      storage[next] = sample
      next += 1
      if next == storage.count {
        next = 0
        filled = true
      }
    }
  }

  public var count: Int { filled ? storage.count : next }

  public var samples: [Float] {
    filled ? Array(storage[next...] + storage[..<next]) : Array(storage[..<next])
  }
}
