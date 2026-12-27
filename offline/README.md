# 离线构建说明

当前验证机提供了 moon、moonc 和 Node.js，但工具链缺少 `lib/core/moon.mod`。MoonBit 在解析模块依赖时就需要这个文件。这里的 `core/` 是为当前项目手写的最小兼容模块，使用编译器识别的模块名 `moonbitlang/core`，仅适用于本项目使用的 2026 年 12 月工具链和 JS 后端。它只覆盖本项目与 MoonBit 自动生成的同步测试驱动所需的接口，不是官方标准库发布包。

- `builtin/base.mbt` 声明编译器基础类型和运算，实现字符串、可增长数组、简单的键值查找和断言。键值查找采用线性扫描，海量不同工具名的场景建议安装完整标准库。
- `prelude/base.mbt` 导出接口。测试由 `moon test` 生成并执行，断言失败会抛出 `Failure`。
- 这个目录不含 trace 解析、统计或任何预置测试结果。根模块没有指向它的依赖。只有显式设置 `MOON_CORE_OVERRIDE` 才会启用。

根目录执行 `./verify.sh` 时，脚本优先使用已有的标准库或已有的覆盖设置。如果两者都没有，才为本次进程设置覆盖路径。独立运行命令时也可在仓库根目录执行以下命令。

```sh
export MOON_CORE_OVERRIDE="$PWD/offline/core"
moon build
moon test
moon run .
```

恢复官方标准库后执行 `unset MOON_CORE_OVERRIDE` 即可。不要将覆盖路径写入全局配置或用于其他 MoonBit 项目。
