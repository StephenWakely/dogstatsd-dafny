// Shared extern for integer-to-string serialization.
module Strings {
  function {:extern} {:axiom} IntToString(n: int): string
    ensures |IntToString(n)| > 0
}
