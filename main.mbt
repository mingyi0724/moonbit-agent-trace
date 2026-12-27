// The Node.js bridge is confined to command-line I/O. No package installation
// or network access is needed.

///|
extern "js" fn arguments() -> FixedArray[String] = "() => process.argv.slice(2)"

///|
extern "js" fn read_input(path : String) -> String =
  #| (path) => {
  #|   try {
  #|     const fs = process.getBuiltinModule("node:fs");
  #|     return fs.readFileSync(path === "-" ? 0 : path, "utf8");
  #|   } catch {
  #|     return "";
  #|   }
  #| }

///|
extern "js" fn set_failure() -> Unit = "() => { process.exitCode = 1; }"

///|
let usage : String =
  #|Usage: moon run . [-- FILE | -- - | -- --json JSON | -- --help]
  #|  No arguments    Compare the buggy and fixed example traces
  #|  FILE            Analyze a UTF-8 trace file
  #|  -               Read a JSON array from standard input
  #|  --json JSON     Analyze an inline JSON array

///|
fn run(args : FixedArray[String]) -> Unit raise @trace.TraceError {
  if args.length() == 0 {
    let buggy = @trace.analyze(@trace.parse_trace(@trace.buggy_trace))
    let fixed = @trace.analyze(@trace.parse_trace(@trace.fixed_trace))
    println("=== buggy ===\n\{buggy.render()}")
    println("\n=== fixed ===\n\{fixed.render()}")
    let calls = buggy.llm_calls - fixed.llm_calls
    let tokens = buggy.input_tokens - fixed.input_tokens
    let ms = buggy.duration_ms - fixed.duration_ms
    println("\nSaved: \{calls} LLM calls, \{tokens} input tokens, \{ms} ms")
    return
  }
  let input = if args.length() == 1 && (args[0] == "--help" || args[0] == "-h") {
    println(usage)
    return
  } else if args.length() == 2 && args[0] == "--json" {
    args[1]
  } else if args.length() == 1 && !(args[0] == "--json") {
    let text = read_input(args[0])
    if text == "" {
      raise @trace.InvalidTrace("cannot read input or input is empty")
    }
    text
  } else {
    raise @trace.InvalidTrace(usage)
  }
  println(@trace.analyze(@trace.parse_trace(input)).render())
}

///|
fn main {
  run(arguments()) catch {
    @trace.InvalidTrace(message) => {
      eprintln("Error: \{message}")
      set_failure()
    }
  }
}
