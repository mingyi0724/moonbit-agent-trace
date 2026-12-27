///|
fn report(text : String) -> @trace.Report raise @trace.TraceError {
  @trace.analyze(@trace.parse_trace(text))
}

///|
fn span(
  name : String,
  op : String,
  cached~ : Bool = false,
  tokens~ : Int64 = 0L,
) -> @trace.Span {
  {
    name,
    op,
    cache_hit: cached,
    input_tokens: tokens,
    output_tokens: 1L,
    duration_ms: 10L,
  }
}

///|
test "buggy totals include every span and identify the slowest" {
  let r = report(@trace.buggy_trace)
  assert_eq(r.span_count, 8)
  assert_eq(r.llm_calls, 6)
  assert_eq(r.tool_calls, 2)
  assert_eq(r.cache_hits, 0)
  assert_eq(r.input_tokens, 1520L)
  assert_eq(r.output_tokens, 180L)
  assert_eq(r.duration_ms, 2000L)
  match r.slowest {
    Some(s) => {
      assert_eq(s.name, "answer")
      assert_eq(s.duration_ms, 400L)
    }
    None => fail("expected a slowest span")
  }
}

///|
test "two uncached weather calls produce exactly one warning" {
  let warnings = report(@trace.buggy_trace).repeated_tools
  assert_eq(warnings.length(), 1)
  assert_eq(warnings[0].name, "weather")
  assert_eq(warnings[0].misses, 2)
}

///|
test "a cache hit counts as a tool call but not as another miss" {
  let r = report(@trace.fixed_trace)
  assert_eq(r.span_count, 4)
  assert_eq(r.llm_calls, 2)
  assert_eq(r.tool_calls, 2)
  assert_eq(r.cache_hits, 1)
  assert_eq(r.input_tokens, 300L)
  assert_eq(r.output_tokens, 100L)
  assert_eq(r.duration_ms, 845L)
  assert_eq(r.repeated_tools.length(), 0)
  assert_eq(r.wasted_input_tokens, 0L)
}

///|
test "empty trace has zero totals and no slowest span" {
  let r = report(" \n [ \t ] \r")
  assert_eq(r.span_count, 0)
  assert_eq(r.llm_calls, 0)
  assert_eq(r.tool_calls, 0)
  assert_eq(r.cache_hits, 0)
  assert_eq(r.duration_ms, 0L)
  assert_eq(r.input_tokens, 0L)
  assert_eq(r.output_tokens, 0L)
  assert_eq(r.wasted_input_tokens, 0L)
  assert_eq(r.repeated_tools.length(), 0)
  if r.slowest is Some(_) {
    fail("empty trace has no slowest span")
  }
}

///|
test "only observe calls after the first contribute to waste" {
  let r = report(@trace.buggy_trace)
  assert_eq(r.observe_calls, 4)
  assert_eq(r.observe_input_tokens, 1040L)
  assert_eq(r.wasted_input_tokens, 840L)
  let mixed = @trace.analyze([
    span("observe_1", "gen_ai.chat", tokens=15L),
    span("observer", "gen_ai.chat", tokens=70L),
    span("observe", "gen_ai.tool", tokens=100L),
    span("observe.2", "gen_ai.chat", tokens=55L),
  ])
  assert_eq(mixed.observe_calls, 2)
  assert_eq(mixed.wasted_input_tokens, 55L)
}

///|
test "tool warnings follow first miss order, ignoring hits and non-tool names" {
  let r = @trace.analyze([
    span("a", "gen_ai.tool", cached=true),
    span("b", "gen_ai.tool"),
    span("a", "gen_ai.tool"),
    span("a", "gen_ai.tool"),
    span("b", "gen_ai.chat", cached=true),
    span("b", "gen_ai.tool"),
    span("b", "gen_ai.tool"),
  ])
  assert_eq(r.cache_hits, 2)
  assert_eq(r.repeated_tools.length(), 2)
  assert_eq(r.repeated_tools[0].name, "b")
  assert_eq(r.repeated_tools[0].misses, 3)
  assert_eq(r.repeated_tools[1].name, "a")
  assert_eq(r.repeated_tools[1].misses, 2)
}

///|
test "agent spans contribute to totals and first span wins a duration tie" {
  let r = @trace.analyze([
    span("root", "gen_ai.invoke_agent", tokens=3000000000L),
    span("plan", "gen_ai.chat", tokens=4000000000L),
  ])
  assert_eq(r.llm_calls, 1)
  assert_eq(r.tool_calls, 0)
  assert_eq(r.input_tokens, 7000000000L)
  assert_eq(r.output_tokens, 2L)
  assert_eq(r.duration_ms, 20L)
  match r.slowest {
    Some(s) => assert_eq(s.name, "root")
    None => fail("expected first span")
  }
}

///|
test "JSON handles escaped names, non-ASCII text, reordered fields and metadata" {
  let text =
    #|[{"extra": {"items":[null,false,-2.5e+2,{"s":"a,b"}]}, "op":"gen_ai.tool",
    #| "cache_hit":true,"output_tokens":2,"duration_ms":0,"input_tokens":3,
    #| "name":"天气 \uD83C\uDF24 \"\u0061\"\\path\/"}]
  let r = report(text)
  assert_eq(r.cache_hits, 1)
  match r.slowest {
    Some(s) => assert_eq(s.name, "天气 🌤 \"a\"\\path/")
    None => fail("a zero-duration span still counts")
  }
}

///|
fn expect_rejected(text : String) -> Unit raise {
  try {
    let _ = report(text)
  } catch {
    @trace.InvalidTrace(_) => return
  }
  fail("invalid trace was accepted")
}

///|
test "malformed JSON and incomplete spans are rejected" {
  let invalid = [
    "", "{}", "[", "[null]", "[{}]", "[] false", "[{]", "[,]", "[{\"name\":\"a\"}]",
  ]
  for i in 0..<invalid.length() {
    expect_rejected(invalid[i])
  }
}

///|
test "valid fields do not mask invalid names, numbers or metadata" {
  let prefix =
    #|[{"op":"gen_ai.chat","duration_ms":1,"output_tokens":0,"cache_hit":false,
  let invalid = [
    "\"name\":\"bad\",\"name\":\"again\",\"input_tokens\":1", "\"name\":\"\\uD800\",\"input_tokens\":1",
    "\"name\":\"\\x\",\"input_tokens\":1", "\"name\":\"a\nb\",\"input_tokens\":1",
    "\"name\":\"a\",\"input_tokens\":-1", "\"name\":\"a\",\"input_tokens\":1.2",
    "\"name\":\"a\",\"input_tokens\":01", "\"name\":\"a\",\"input_tokens\":9223372036854775808",
    "\"name\":\"a\",\"input_tokens\":0,\"extra\":[1,]", "\"name\":\"a\",\"input_tokens\":0,\"extra\":2e-",
  ]
  for i in 0..<invalid.length() {
    expect_rejected(prefix + invalid[i] + "}]")
  }
  expect_rejected(
    "[{\"name\":\"a\",\"op\":\"x\",\"duration_ms\":0,\"input_tokens\":1,\"output_tokens\":0,\"cache_hit\":1}]",
  )
}

///|
test "terminal control characters in span names are neutralized" {
  let r = @trace.analyze([span("bad\nname", "gen_ai.tool")])
  let clean = @trace.analyze([span("bad?name", "gen_ai.tool")])
  assert_eq(r.render(), clean.render())
}

///|
test "Int64 range is checked for totals as well as individual counters" {
  let text =
    #|[{"name":"a","op":"gen_ai.chat","input_tokens":9223372036854775807,
    #|  "output_tokens":0,"duration_ms":0,"cache_hit":false}]
  let spans = @trace.parse_trace(text)
  assert_eq(@trace.analyze(spans).input_tokens, 9223372036854775807L)
  spans.push(span("b", "gen_ai.chat", tokens=1L))
  try {
    let _ = @trace.analyze(spans)
  } catch {
    @trace.InvalidTrace(_) => return
  }
  fail("counter silently overflowed")
}

///|
test "empty report is readable and stable" {
  let expected =
    #|Spans: 0 | LLM calls: 0 | Tool calls: 0 | Cache hits: 0
    #|Tokens: 0 input / 0 output
    #|Total duration: 0 ms
    #|Slowest span: none
    #|Observe: 0 calls, 0 input tokens
    #|Estimated waste: 0 repeated observe input tokens
    #|Repeated tools: none
  assert_eq(report("[]").render(), expected)
}
