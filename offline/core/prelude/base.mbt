///|
pub using @builtin {
  type String,
  type Int,
  type Bool,
  type Unit,
  type Error,
  type FixedArray,
  println,
}

///|
pub using @builtin {
  type UInt16,
  type Char,
  type StringView,
  type Int64,
  type Option,
  type Failure,
  type InspectError,
  type SnapshotError,
  fail,
}

///|
pub using @builtin {type Array, type Map, type StringBuilder}

///|
pub using @builtin {type Int32}

///|
pub using @builtin {trait Eq}

///|
pub using @builtin {trait Show}

///|
pub using @builtin {eprintln}

///|
pub using @builtin {trait Add, trait Sub, trait Mul, trait Compare}

///|
pub using @builtin {assert_eq}
