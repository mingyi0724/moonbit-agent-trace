///|
/// A completed operation. Durations and token counts are non-negative.
pub(all) struct Span {
  name : String
  op : String
  duration_ms : Int64
  input_tokens : Int64
  output_tokens : Int64
  cache_hit : Bool
}

///|
/// A tool with at least two cache misses.
pub struct RepeatedTool {
  name : String
  misses : Int32
}

///|
/// All totals include cached spans exactly as recorded.
pub struct Report {
  span_count : Int32
  llm_calls : Int32
  tool_calls : Int32
  cache_hits : Int32
  input_tokens : Int64
  output_tokens : Int64
  duration_ms : Int64
  slowest : Span?
  repeated_tools : Array[RepeatedTool]
  observe_calls : Int32
  observe_input_tokens : Int64
  wasted_input_tokens : Int64
}

///|
pub(all) suberror TraceError {
  InvalidTrace(String)
}

///|
const MAX_COUNT : Int64 = 9223372036854775807L

///|
fn checked_sum(
  total : Int64,
  n : Int64,
  field : String,
) -> Int64 raise TraceError {
  if n < 0L || total > MAX_COUNT - n {
    raise InvalidTrace("\{field} is negative or its total exceeds Int64")
  }
  total + n
}

// Recognize numbered steps such as observe_2, without matching "observer".

///|
fn is_observe(name : String) -> Bool {
  if name == "observe" {
    return true
  }
  if name.length() <= 7 || !(name[0:7].to_owned() == "observe") {
    return false
  }
  match name[7] {
    '.' | '_' | '-' | ':' | ' ' | '#' | '/' => true
    _ => false
  }
}

///|
/// Inspect spans in trace order. The first observe is the baseline and the
/// first longest span wins ties. Cache hits never count toward tool warnings.
pub fn analyze(spans : Array[Span]) -> Report raise TraceError {
  let mut llm_calls = 0
  let mut tool_calls = 0
  let mut cache_hits = 0
  let mut input_tokens = 0L
  let mut output_tokens = 0L
  let mut duration_ms = 0L
  let mut slowest : Span? = None
  let mut observe_calls = 0
  let mut observe_input_tokens = 0L
  let mut wasted_input_tokens = 0L
  let misses : Map[String, Int32] = Map([])
  let tools = []
  for i in 0..<spans.length() {
    let span = spans[i]
    input_tokens = checked_sum(input_tokens, span.input_tokens, "input_tokens")
    output_tokens = checked_sum(
      output_tokens,
      span.output_tokens,
      "output_tokens",
    )
    duration_ms = checked_sum(duration_ms, span.duration_ms, "duration_ms")
    if span.cache_hit {
      cache_hits += 1
    }
    match slowest {
      Some(best) if best.duration_ms >= span.duration_ms => ()
      _ => slowest = Some(span)
    }
    match span.op {
      "gen_ai.chat" => {
        llm_calls += 1
        if is_observe(span.name) {
          // Both sums are bounded by the checked total input count.
          if observe_calls > 0 {
            wasted_input_tokens += span.input_tokens
          }
          observe_input_tokens += span.input_tokens
          observe_calls += 1
        }
      }
      "gen_ai.tool" => {
        tool_calls += 1
        if !span.cache_hit {
          match misses.get(span.name) {
            Some(n) => misses.set(span.name, n + 1)
            None => {
              tools.push(span.name)
              misses.set(span.name, 1)
            }
          }
        }
      }
      _ => ()
    }
  }
  let repeated_tools = []
  for i in 0..<tools.length() {
    let name = tools[i]
    if misses.get(name) is Some(n) && n > 1 {
      repeated_tools.push(RepeatedTool::{ name, misses: n, })
    }
  }
  {
    span_count: spans.length(),
    llm_calls,
    tool_calls,
    cache_hits,
    input_tokens,
    output_tokens,
    duration_ms,
    slowest,
    repeated_tools,
    observe_calls,
    observe_input_tokens,
    wasted_input_tokens,
  }
}
