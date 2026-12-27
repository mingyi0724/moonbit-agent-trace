///|
/// A trace-specific JSON reader. It builds spans directly and skips unrelated
/// metadata so that no intermediate JSON tree is needed.
priv struct Reader {
  text : String
  mut pos : Int32
}

///|
fn Reader::error(self : Reader, reason : String) -> TraceError {
  InvalidTrace("offset \{self.pos}: \{reason}")
}

///|
fn Reader::peek(self : Reader) -> Int32 {
  if self.pos < self.text.length() {
    self.text[self.pos].to_int()
  } else {
    -1
  }
}

///|
fn Reader::take(self : Reader, c : Int32) -> Bool {
  if self.peek() == c {
    self.pos += 1
    true
  } else {
    false
  }
}

///|
fn Reader::space(self : Reader) -> Unit {
  while self.peek() is (' ' | '\n' | '\r' | '\t') {
    self.pos += 1
  }
}

///|
fn Reader::expect(self : Reader, c : Char) -> Unit raise TraceError {
  if !self.take(c.to_int()) {
    raise self.error("expected '\{c.to_string()}'")
  }
}

///|
fn Reader::hex4(self : Reader) -> Int32 raise TraceError {
  let mut value = 0
  for _ in 0..<4 {
    let c = self.peek()
    let digit = match c {
      '0'..<='9' => c - '0'
      'a'..<='f' => c - 'a' + 10
      'A'..<='F' => c - 'A' + 10
      _ => raise self.error("invalid Unicode escape")
    }
    self.pos += 1
    value = value * 16 + digit
  }
  value
}

// Only called with a validated Unicode scalar.

///|
fn scalar_char(value : Int32) -> Char = "%identity"

///|
fn Reader::escape(self : Reader) -> Char raise TraceError {
  let c = self.peek()
  if c == -1 {
    raise self.error("unfinished escape")
  }
  self.pos += 1
  match c {
    '"' => '"'
    '\\' => '\\'
    '/' => '/'
    'b' => '\b'
    'f' => '\u{c}'
    'n' => '\n'
    'r' => '\r'
    't' => '\t'
    'u' => {
      let high = self.hex4()
      if high >= 0xd800 && high <= 0xdbff {
        self.expect('\\')
        self.expect('u')
        let low = self.hex4()
        if low < 0xdc00 || low > 0xdfff {
          raise self.error("invalid surrogate pair")
        }
        scalar_char(0x10000 + (high - 0xd800) * 1024 + low - 0xdc00)
      } else if high >= 0xdc00 && high <= 0xdfff {
        raise self.error("unpaired low surrogate")
      } else {
        scalar_char(high)
      }
    }
    _ => raise self.error("invalid escape")
  }
}

///|
fn Reader::string(self : Reader) -> String raise TraceError {
  self.expect('"')
  let out = StringBuilder()
  let mut start = self.pos
  while self.pos < self.text.length() {
    match self.peek() {
      '"' => {
        out.write_view(self.text[start:self.pos])
        self.pos += 1
        return out.to_string()
      }
      '\\' => {
        out.write_view(self.text[start:self.pos])
        self.pos += 1
        out.write_char(self.escape())
        start = self.pos
      }
      0..<=31 => raise self.error("unescaped control character")
      _ => self.pos += 1
    }
  }
  raise self.error("unterminated string")
}

///|
fn Reader::literal(self : Reader, word : String) -> Unit raise TraceError {
  for i in 0..<word.length() {
    if !self.take(word[i].to_int()) {
      raise self.error("expected \{word}")
    }
  }
}

///|
fn Reader::boolean(self : Reader) -> Bool raise TraceError {
  match self.peek() {
    't' => {
      self.literal("true")
      true
    }
    'f' => {
      self.literal("false")
      false
    }
    _ => raise self.error("expected boolean for cache_hit")
  }
}

///|
fn Reader::count(self : Reader, field : String) -> Int64 raise TraceError {
  if self.take('0') {
    return 0L
  }
  if !(self.peek() is ('1'..<='9')) {
    raise self.error("expected non-negative integer for \{field}")
  }
  let mut n = 0L
  while self.peek() is ('0'..<='9') {
    let digit = (self.peek() - '0').to_int64()
    if n > 922337203685477580L || (n == 922337203685477580L && digit > 7L) {
      raise self.error("\{field} exceeds Int64")
    }
    n = n * 10L + digit
    self.pos += 1
  }
  n
}

///|
fn Reader::digits(self : Reader) -> Unit raise TraceError {
  let start = self.pos
  while self.peek() is ('0'..<='9') {
    self.pos += 1
  }
  if self.pos == start {
    raise self.error("expected a digit")
  }
}

// Unknown fields may contain arbitrary JSON, including nested objects.

///|
fn Reader::skip_value(self : Reader, depth : Int32) -> Unit raise TraceError {
  if depth > 64 {
    raise self.error("metadata nesting exceeds 64 levels")
  }
  match self.peek() {
    '"' => {
      let _ = self.string()
    }
    't' => self.literal("true")
    'f' => self.literal("false")
    'n' => self.literal("null")
    '{' | '[' => {
      let object = self.peek() == '{'
      let close = if object { '}' } else { ']' }
      self.pos += 1
      self.space()
      if self.take(close.to_int()) {
        return
      }
      while true {
        if object {
          let _ = self.string()
          self.space()
          self.expect(':')
          self.space()
        }
        self.skip_value(depth + 1)
        self.space()
        if self.take(close.to_int()) {
          break
        }
        self.expect(',')
        self.space()
      }
    }
    _ => {
      let _ = self.take('-')
      if !self.take('0') {
        self.digits()
      }
      if self.take('.') {
        self.digits()
      }
      if self.take('e') || self.take('E') {
        let _ = self.take('+') || self.take('-')
        self.digits()
      }
    }
  }
}

///|
/// Each position corresponds to the bit set when the field is parsed.
let required_fields : FixedArray[String] = [
  "name", "op", "duration_ms", "input_tokens", "output_tokens", "cache_hit",
]

///|
fn Reader::span(self : Reader) -> Span raise TraceError {
  self.expect('{')
  self.space()
  let mut name = ""
  let mut op = ""
  let mut duration_ms = 0L
  let mut input_tokens = 0L
  let mut output_tokens = 0L
  let mut cache_hit = false
  let mut seen = 0
  if !self.take('}') {
    while true {
      let key = self.string()
      self.space()
      self.expect(':')
      self.space()
      let flag = match key {
        "name" => {
          name = self.string()
          1
        }
        "op" => {
          op = self.string()
          2
        }
        "duration_ms" => {
          duration_ms = self.count(key)
          4
        }
        "input_tokens" => {
          input_tokens = self.count(key)
          8
        }
        "output_tokens" => {
          output_tokens = self.count(key)
          16
        }
        "cache_hit" => {
          cache_hit = self.boolean()
          32
        }
        _ => {
          self.skip_value(0)
          0
        }
      }
      if (seen & flag) != 0 {
        raise self.error("duplicate field \{key}")
      }
      seen = seen | flag
      self.space()
      if self.take('}') {
        break
      }
      self.expect(',')
      self.space()
    }
  }
  for i in 0..<required_fields.length() {
    if (seen & (1 << i)) == 0 {
      raise self.error("missing field \{required_fields[i]}")
    }
  }
  { name, op, duration_ms, input_tokens, output_tokens, cache_hit, }
}

///|
/// Read a complete JSON array. Error offsets are zero-based UTF-16 code units.
pub fn parse_trace(text : String) -> Array[Span] raise TraceError {
  let r = Reader::{ text, pos: 0, }
  let spans = []
  r.space()
  r.expect('[')
  r.space()
  if !r.take(']') {
    while true {
      spans.push(r.span())
      r.space()
      if r.take(']') {
        break
      }
      r.expect(',')
      r.space()
    }
  }
  r.space()
  if r.pos != text.length() {
    raise r.error("trailing data")
  }
  spans
}
