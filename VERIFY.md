# 验证记录

验证环境为 Linux，使用 moon 0.1.20261218、moonc v1.0.0-rc3+59b6157b9、Node.js v24.22.1 和 JS 后端。

预装工具链缺少官方 `moonbitlang/core`，标准库下载未成功。本次运行使用仓库内的 [offline/core](offline/README.md)，没有安装第三方依赖。完整官方标准库环境尚未实测。

## 复现

先将安装 MoonBit 的主目录设为 `HOME`，在仓库根目录执行以下命令。

```sh
export PATH="$HOME/.moon/bin:$PATH"
export MOON_CORE_OVERRIDE="$PWD/offline/core"
moon build
moon test
moon run .
```

也可以在配置好 `PATH` 后直接执行 `./verify.sh`。脚本中设置的覆盖路径仅在该进程内有效。

## 实际结果

| 命令 | 输出摘要 |
| --- | --- |
| `moon build` | 退出码 0，生成 `_build/js/debug/build/moonbit-agent-trace.js` |
| `moon test` | `Total tests: 13, passed: 13, failed: 0.` |
| `moon test --release --deny-warn` | `Total tests: 13, passed: 13, failed: 0.` |
| `moon run .` | buggy 共 8 条、6 次 LLM、4 次 observe，提示 weather 未命中 2 次。fixed 共 4 条、2 次 LLM、1 次命中，无重复告警。末行是 `Saved: 4 LLM calls, 1220 input tokens, 1155 ms` |
| `moon fmt --check` 和 `moon check --deny-warn` | 通过，兼容模块也已单独检查 |
| `./verify.sh` | 构建、测试和示例通过。文件、标准输入、内联 JSON 三种方式对同一份样例生成完全相同的报告。缺少字段的输入 `[{}]` 返回退出码 1 并报告 `missing field name` |

[单元测试](trace/trace_test.mbt) 覆盖 token 合计、缓存命中、重复工具的分组和顺序、空 trace、重复 observe、其他操作类型、耗时并列、Unicode、非法 JSON、整数溢出及报告文本。[README](README.md) 中的两份示例报告取自实际运行输出。

## 额外核对

- 将源码复制到不含任何 `_build` 缓存的新目录后，重新运行 `./verify.sh` 通过。`moon run .`、Release 运行结果、直接用 Node.js 执行构建产物的输出均与 README 示例逐行一致。
- 另用临时 Python 脚本生成 21 组混合 trace（固定随机种子 1212，每组 0 至 400 条），独立汇总各字段和告警顺序，与实际 CLI 输出逐行比对，21 组全部一致。另测的 6 组非法输入均返回退出码 1，错误只写入标准错误。这些额外检查不计入 13 项 MoonBit 单元测试。
