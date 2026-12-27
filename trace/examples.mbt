///|
/// A loop asks for the same weather twice and keeps observing the result.
pub let buggy_trace : String =
  #|[
  #|  {"name":"plan",    "op":"gen_ai.chat","duration_ms":320,"input_tokens":120,"output_tokens":40,"cache_hit":false},
  #|  {"name":"weather", "op":"gen_ai.tool","duration_ms":180,"input_tokens":0,  "output_tokens":0, "cache_hit":false},
  #|  {"name":"observe", "op":"gen_ai.chat","duration_ms":200,"input_tokens":200,"output_tokens":20,"cache_hit":false},
  #|  {"name":"observe", "op":"gen_ai.chat","duration_ms":220,"input_tokens":240,"output_tokens":20,"cache_hit":false},
  #|  {"name":"weather", "op":"gen_ai.tool","duration_ms":180,"input_tokens":0,  "output_tokens":0, "cache_hit":false},
  #|  {"name":"observe", "op":"gen_ai.chat","duration_ms":240,"input_tokens":280,"output_tokens":20,"cache_hit":false},
  #|  {"name":"observe", "op":"gen_ai.chat","duration_ms":260,"input_tokens":320,"output_tokens":20,"cache_hit":false},
  #|  {"name":"answer",  "op":"gen_ai.chat","duration_ms":400,"input_tokens":360,"output_tokens":60,"cache_hit":false}
  #|]

///|
/// A cache serves the second request and the agent goes directly to the answer.
pub let fixed_trace : String =
  #|[
  #|  {"name":"plan",    "op":"gen_ai.chat","duration_ms":320,"input_tokens":120,"output_tokens":40,"cache_hit":false},
  #|  {"name":"weather", "op":"gen_ai.tool","duration_ms":180,"input_tokens":0,  "output_tokens":0, "cache_hit":false},
  #|  {"name":"weather", "op":"gen_ai.tool","duration_ms":5,  "input_tokens":0,  "output_tokens":0, "cache_hit":true},
  #|  {"name":"answer",  "op":"gen_ai.chat","duration_ms":340,"input_tokens":180,"output_tokens":60,"cache_hit":false}
  #|]
