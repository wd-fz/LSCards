/// A value, never a process-wide random generator. Mask every left shift so
/// JavaScript and the Dart VM traverse exactly the same 32-bit sequence.
final class XorShift32 {
  XorShift32(int seed) : state = (seed & mask) == 0 ? 0x9e3779b9 : seed & mask;

  static const mask = 0xffffffff;
  final int state;

  XorShift32 next() {
    var x = state;
    x ^= (x << 13) & mask;
    x ^= x >>> 17;
    x ^= (x << 5) & mask;
    return XorShift32(x);
  }

  (int, XorShift32) take(int limit) {
    if (limit <= 0 || limit > mask) throw RangeError.range(limit, 1, mask);
    // The generator visits 1..2^32-1. Reject the tail to avoid modulo bias.
    final max = mask - mask % limit;
    var rng = next();
    while (rng.state > max) {
      rng = rng.next();
    }
    return ((rng.state - 1) % limit, rng);
  }

  (List<T>, XorShift32) shuffle<T>(Iterable<T> items) {
    final result = items.toList();
    var rng = this;
    for (var i = result.length - 1; i > 0; i--) {
      final (j, next) = rng.take(i + 1);
      final old = result[i];
      result[i] = result[j];
      result[j] = old;
      rng = next;
    }
    return (List<T>.unmodifiable(result), rng);
  }
}
