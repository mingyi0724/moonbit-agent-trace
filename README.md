# moonbit-agent-trace

用 MoonBit 分析 AI Agent 的 JSON trace，定位重复工具调用、反复观察结果造成的 token 开销和最慢的操作。输入一组 spans，输出一份可读的文本报告。所有数据在本地处理。

内置示例展示了一个天气查询循环。修复后，LLM 调用从 6 次降到 2 次，输入从 1520 降到 300 个 token，第二次天气查询命中缓存。可以直接运行示例，也可以将分析库接入自己的 MoonBit 程序。

## 快速运行

安装 [MoonBit CLI](https://www.moonbitlang.com/download/) 和 [Node.js](https://nodejs.org/) 22.3 或更高版本。Linux 和 macOS 可按下列命令安装 MoonBit。已有工具链时跳过第一行。

```sh
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash
export PATH="$HOME/.moon/bin:$PATH"
moon version --all
node --version
```

在仓库根目录运行一次完整验收。脚本会检查格式、构建项目、运行 Debug 和 Release 单元测试、打印两份报告，并核对命令行的输入与错误处理。

```sh
./verify.sh
```

也可以逐条执行。项目使用 `moon.mod` 和 `moon.pkg`，默认编译到 JavaScript，无第三方 MoonBit 或 npm 依赖。

```sh
moon build
moon test
moon run .
```

**如果工具链缺少标准库**，上述独立命令会报 `Cannot inject the standard library`。本次验证机就缺少 `lib/core/moon.mod`。在仓库根目录用下面的命令启用随仓库提供的最小兼容模块。`verify.sh` 会在需要时自动选择它。

```sh
export MOON_CORE_OVERRIDE="$PWD/offline/core"
moon build
moon test
moon run .
```

兼容模块仅用于该项目和已验证的 JS 工具链。切换项目或恢复官方库后执行 `unset MOON_CORE_OVERRIDE`。详见[离线说明](offline/README.md)和[实测记录](VERIFY.md)。

## 分析自己的 trace

```sh
moon run . -- examples/trace.json
moon run . -- - < examples/trace.json
moon run . -- --json '[]'
moon run . -- --help
```

`--` 后的参数传给程序。支持 UTF-8 文件、标准输入和内联 JSON。包含实际运行数据时建议使用文件或管道，避免把内容留在 shell 历史记录里。无效输入会写入标准错误并返回非零退出码。

输入是一个 JSON 数组，每个对象必须包含以下六个字段。完整文件见 [examples/trace.json](examples/trace.json)。

```json
[
  {
    "name": "weather",
    "op": "gen_ai.tool",
    "duration_ms": 130,
    "input_tokens": 0,
    "output_tokens": 0,
    "cache_hit": false
  }
]
```

- `name` 和 `op` 是字符串，`cache_hit` 是布尔值。
- `duration_ms`、`input_tokens` 和 `output_tokens` 是十进制非负整数。单项和累计值都须在有符号 64 位整数范围内。
- 字段次序不限。缺少或重复必填字段、类型错误、非法转义和数组后的多余内容都会报错。支持空数组，额外元数据会被校验后跳过。

## 无参数示例输出

```text
=== buggy ===
Spans: 8 | LLM calls: 6 | Tool calls: 2 | Cache hits: 0
Tokens: 1520 input / 180 output
Total duration: 2000 ms
Slowest span: answer (400 ms)
Observe: 4 calls, 1040 input tokens
Estimated waste: 840 repeated observe input tokens
WARNING: weather called 2 times without a cache hit

=== fixed ===
Spans: 4 | LLM calls: 2 | Tool calls: 2 | Cache hits: 1
Tokens: 300 input / 100 output
Total duration: 845 ms
Slowest span: answer (340 ms)
Observe: 0 calls, 0 input tokens
Estimated waste: 0 repeated observe input tokens
Repeated tools: none

Saved: 4 LLM calls, 1220 input tokens, 1155 ms
```

## 统计口径

| 指标 | 计算规则 |
| --- | --- |
| Span 和调用数 | 每条记录计一次。只有 `gen_ai.chat` 计为 LLM，只有 `gen_ai.tool` 计为工具。缓存命中仍计为调用。 |
| 缓存与 token | 对所有记录统计 `cache_hit == true` 的次数，并分别累计输入和输出。包括 `gen_ai.invoke_agent` 等其他操作。 |
| 总耗时与最慢 span | 累加所有 `duration_ms`。并行或嵌套时，这个数可能超过实际经过时间。最慢项并列时取先出现者，空数组显示 `none`。 |
| 重复工具 | 只对未命中缓存的工具按名称精确分组。某组至少两次未命中就告警一次，按首次未命中的顺序输出。数据中没有调用参数，因此同名告警需要结合业务判断。 |
| 估算浪费 | 按数组顺序将首次 observe 视为必要调用，仅合计后续 observe 类 LLM 调用的输入 token。它是排查线索，不能证明这些调用都可以删除。 |

observe 类名称区分大小写，支持 `observe` 和以 `observe` 加分隔符开头的名称，例如 `observe_2`、`observe.3`。支持的分隔符有点、下划线、短横线、冒号、空格、井号和斜杠。`observer` 不计入。

示例中 4 次 observe 的输入分别是 200、240、280、320，共 1040。扣除首次的 200 后，估算浪费为 **840**。末行 `Saved` 对比两条完整 trace，输入减少的 **1220** 还包含其他调用的变化。

## 设计与库接口

- [trace/parse.mbt](trace/parse.mbt) 实现针对 span 数组的 MoonBit JSON 解析器。验证机无法使用标准库 `@json`，因此按字段直接构造 `Span`，支持字符串转义和 Unicode 代理对。额外元数据的递归深度上限为 64，错误位置按从零开始的 UTF-16 码元偏移报告。
- [trace/analyze.mbt](trace/analyze.mbt) 按输入顺序累计统计量，再汇总同名工具的未命中次数。分析逻辑与终端和文件系统无关。
- [trace/report.mbt](trace/report.mbt) 生成文本，替换名称中的控制字符。[trace/examples.mbt](trace/examples.mbt) 包含两份原始 JSON，走与用户输入相同的解析路径。
- [main.mbt](main.mbt) 负责命令行参数、示例对比和错误退出。通过 Node.js 内置接口读取文件或标准输入，单次运行会将整份 trace 读入内存。

同模块的其他包在 `moon.pkg` 导入 `"agent-trace/moonbit-agent-trace/trace"` 后即可使用。完整公开接口见 [trace/pkg.generated.mbti](trace/pkg.generated.mbti)。

```moonbit
fn summarize(text : String) -> String raise @trace.TraceError {
  let spans = @trace.parse_trace(text)
  let report = @trace.analyze(spans)
  report.render()
}
```

## 许可证

[MIT](LICENSE)
