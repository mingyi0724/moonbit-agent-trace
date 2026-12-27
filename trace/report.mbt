// Keep control characters in externally supplied names out of the terminal.

///|
fn display_name(name : String) -> String {
  let out = StringBuilder()
  let mut start = 0
  for i in 0..<name.length() {
    let c = name[i].to_int()
    if c < 32 || (c >= 127 && c <= 159) {
      out.write_view(name[start:i])
      out.write_string("?")
      start = i + 1
    }
  }
  out.write_view(name[start:])
  out.to_string()
}

///|
/// Format a stable text report with one warning per tool, in first-miss order.
pub fn Report::render(self : Report) -> String {
  let out = StringBuilder()
  out.write_string(
    "Spans: \{self.span_count} | LLM calls: \{self.llm_calls} | Tool calls: \{self.tool_calls} | Cache hits: \{self.cache_hits}\n",
  )
  out.write_string(
    "Tokens: \{self.input_tokens} input / \{self.output_tokens} output\n",
  )
  out.write_string("Total duration: \{self.duration_ms} ms\n")
  match self.slowest {
    Some(span) =>
      out.write_string(
        "Slowest span: \{display_name(span.name)} (\{span.duration_ms} ms)\n",
      )
    None => out.write_string("Slowest span: none\n")
  }
  out.write_string(
    "Observe: \{self.observe_calls} calls, \{self.observe_input_tokens} input tokens\n",
  )
  out.write_string(
    "Estimated waste: \{self.wasted_input_tokens} repeated observe input tokens",
  )
  if self.repeated_tools.length() == 0 {
    out.write_string("\nRepeated tools: none")
  } else {
    for i in 0..<self.repeated_tools.length() {
      let tool = self.repeated_tools[i]
      out.write_string(
        "\nWARNING: \{display_name(tool.name)} called \{tool.misses} times without a cache hit",
      )
    }
  }
  out.to_string()
}
