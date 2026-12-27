///|
#builtin
pub type String

///|
#builtin
#alias(Int32)
pub type Int

///|
#builtin
pub type Bool

///|
#builtin
pub type Unit

///|
#builtin
pub type Error

///|
#builtin
pub type FixedArray[T]

///|
pub fn println(s : String) -> Unit = "%println"

///|
#builtin
pub type UInt16

///|
#builtin
pub type Char

///|
#builtin
pub type StringView

///|
#builtin
pub type Int64

///|
#builtin
pub(all) enum Option[T] {
  None
  Some(T)
}

///|
pub(all) suberror Failure {
  Failure(String)
}

///|
pub(all) suberror InspectError {
  InspectError(String)
}

///|
pub(all) suberror SnapshotError {
  SnapshotError(String)
}

///|
pub fn fail(msg : String) -> Unit raise Failure {
  raise Failure(msg)
}

///|
pub fn String::length(self : String) -> Int32 = "%string_length"

///|
#alias("_[_]")
pub fn String::get(self : String, i : Int32) -> UInt16 = "%string_get"

///|
pub fn UInt16::to_int(self : UInt16) -> Int32 = "%u16_to_i32"

///|
pub fn Int32::to_int64(self : Int32) -> Int64 = "%i32_to_i64"

///|
pub fn Char::to_int(self : Char) -> Int32 = "%char_to_int"

///|
pub fn[A] FixedArray::make(n : Int32, x : A) -> FixedArray[A] = "%fixedarray.make"

///|
#alias("_[_]")
pub fn[A] FixedArray::get(self : FixedArray[A], i : Int32) -> A = "%fixedarray.get"

///|
#alias("_[_]=_")
pub fn[A] FixedArray::set(self : FixedArray[A], i : Int32, x : A) -> Unit = "%fixedarray.set"

///|
pub fn[A] FixedArray::length(self : FixedArray[A]) -> Int32 = "%fixedarray.length"

///|
pub(all) struct Array[T] {
  mut buf : FixedArray[T]
  mut len : Int32
}

///|
pub(all) struct Map[K, V] {
  pairs : Array[(K, V)]
}

///|
pub(all) struct StringBuilder {
  mut data : String
}

///|
pub fn StringBuilder::StringBuilder(capacity~ : Int32 = 0) -> StringBuilder {
  let _ = capacity
  { data: "", }
}

///|
pub(open) trait Eq {
  fn equal(Self, Self) -> Bool
}

///|
pub impl Eq for String with fn equal(s, t) = "%string_eq"

///|
pub impl Eq for Int32 with fn equal(s, t) = "%i32_eq"

///|
pub(open) trait Show {
  fn to_string(Self) -> String
}

///|
pub impl Show for Int32 with fn to_string(n) {
  format_int(n.to_int64())
}

///|
pub impl Show for Int64 with fn to_string(n) {
  format_int(n)
}

///|
pub impl Show for String with fn to_string(s) {
  s
}

///|
pub fn StringBuilder::to_string(self : StringBuilder) -> String {
  self.data
}

///|
pub fn StringBuilder::write_string(self : StringBuilder, text : String) -> Unit {
  self.data = self.data + text
}

///|
pub fn StringBuilder::write_char(self : StringBuilder, c : Char) -> Unit {
  self.write_string(c.to_string())
}

///|
pub extern "js" fn Char::to_string(c : Char) -> String = "(c) => String.fromCodePoint(c)"

///|
pub fn[K, V] Map::from_array(items : ArrayView[(K, V)]) -> Map[K, V] {
  let pairs = []
  for i in 0..<items.length() {
    pairs.push(items[i])
  }
  { pairs, }
}

///|
pub fn[K : Eq, V] Map::set(self : Map[K, V], key : K, value : V) -> Unit {
  for i in 0..<self.pairs.length() {
    if self.pairs[i].0 == key {
      self.pairs.buf[i] = (key, value)
      return
    }
  }
  self.pairs.push((key, value))
}

///|
pub fn[K : Eq, V] Map::get(self : Map[K, V], key : K) -> V? {
  for i in 0..<self.pairs.length() {
    if self.pairs[i].0 == key {
      return Some(self.pairs[i].1)
    }
  }
  None
}

///|
pub fn[T : Show] StringBuilder::write(self : StringBuilder, x : T) -> Unit {
  self.write_string(x.to_string())
}

///|
#alias("_[_:_]")
pub fn String::view(
  self : String,
  start~ : Int32 = 0,
  end~ : Int32 = self.length(),
) -> StringView {
  make_view(self, start, end)
}

///|
fn make_view(s : String, start : Int32, end : Int32) -> StringView = "%stringview.make"

///|
fn StringView::source(self : StringView) -> String = "%stringview.str"

///|
fn StringView::begin(self : StringView) -> Int32 = "%stringview.start"

///|
fn StringView::end(self : StringView) -> Int32 = "%stringview.end"

///|
extern "js" fn slice(s : String, start : Int32, end : Int32) -> String = "(s, start, end) => s.slice(start, end)"

///|
pub fn StringView::to_owned(self : StringView) -> String {
  slice(self.source(), self.begin(), self.end())
}

///|
pub fn StringBuilder::write_view(
  self : StringBuilder,
  value : StringView,
) -> Unit {
  self.write_string(value.to_owned())
}

///|
pub(all) struct ArrayView[T] {
  buf : FixedArray[T]
  start : Int32
  end : Int32
}

///|
pub fn[T] ArrayView::length(self : ArrayView[T]) -> Int32 {
  self.end - self.start
}

///|
#alias("_[_]")
pub fn[T] ArrayView::get(self : ArrayView[T], i : Int32) -> T {
  self.buf[self.start + i]
}

///|
pub extern "js" fn eprintln(s : String) -> Unit = "(s) => console.error(s)"

///|
pub fn[A] Array::length(self : Array[A]) -> Int32 {
  self.len
}

///|
#alias("_[_]")
pub fn[A] Array::get(self : Array[A], i : Int32) -> A {
  self.buf[i]
}

///|
pub fn[A] Array::push(self : Array[A], item : A) -> Unit {
  if self.buf.length() == self.len {
    let next = FixedArray::make(self.len * 2 + 1, item)
    for i in 0..<self.len {
      next[i] = self.buf[i]
    }
    self.buf = next
  }
  self.buf[self.len] = item
  self.len += 1
}

///|
extern "js" fn format_int(x : Int64) -> String = "(x) => String(x)"

///|
pub fn[K, V] Map::Map(items : ArrayView[(K, V)]) -> Map[K, V] {
  Map::from_array(items)
}

///|
pub(open) trait Add {
  fn add(Self, Self) -> Self
}

///|
pub(open) trait Sub {
  fn sub(Self, Self) -> Self
}

///|
pub(open) trait Mul {
  fn mul(Self, Self) -> Self
}

///|
pub(open) trait Compare {
  fn compare(Self, Self) -> Int32
  fn lt(Self, Self) -> Bool
  fn gt(Self, Self) -> Bool
  fn ge(Self, Self) -> Bool
}

///|
pub impl Add for Int64 with fn add(x, y) = "%i64_add"

///|
pub impl Sub for Int64 with fn sub(x, y) = "%i64_sub"

///|
pub impl Mul for Int64 with fn mul(x, y) = "%i64_mul"

///|
pub impl Eq for Int64 with fn equal(x, y) = "%i64_eq"

///|
pub impl Compare for Int64 with fn compare(x, y) = "%i64_compare"

///|
pub impl Compare for Int64 with fn lt(x, y) = "%i64.lt"

///|
pub impl Compare for Int64 with fn gt(x, y) = "%i64.gt"

///|
pub impl Compare for Int64 with fn ge(x, y) = "%i64.ge"

///|
pub fn[T : Eq + Show] assert_eq(actual : T, expected : T) -> Unit raise Failure {
  if !(actual == expected) {
    fail("expected \{expected}, got \{actual}")
  }
}
