# 安装前静态兼容与文件预览

```powershell
vbuilder-cli studio extensions examples/addons/blender_lod_chain/plugin.json build/preview_lang.json --json
```

给出 1–128 个本地 JSON 文件。报告 `vbuilder.studio.extensions/1`，只读比较候选集，不扫描或运行插件，不联网、不安装、不修改授权、禁用表或偏好。显式输入路径就是来源；`local_source` 与 `manifest_sha256` 标识这份本地内容，不证明远端仓库、签名或发布者身份。

- `data_only`：现有 locale、keymap、motion 包，ID 按文件名（不含 .json），默认版本 1.0.0。使用原数据包校验器并额外限制顶层字段，不允许 entry、脚本、命令、权限或对可执行插件的依赖。
- `native_code`：`vbuilder.plugin/1` 的 Wang 插件，API `vb:wang-plugin/1`，默认入口 `src/plugin.wang`。原生源码不是安全沙箱。声明的能力和实际系统权限不等价。
- `sandbox_code`：`runtime:"wasm"`，API `vb:plugin/1`，需要 `wasm` 指定 .wasm 或 .json IR。IR 即便以 JSON 存储也是可执行内容，预览不解码、编译或验证模块。
- `capabilities` 按现有插件目录展示请求和风险，不自动授予权限。可执行内容即使声明零能力也标记 `requires_review:true`。不根据清单 URL 自动获取其他文件。

## 兼容声明

下面是可选顶层字段，版本只接受三个无前导零的非负十进制数，每段最多 6 位。min 含下限、before 不含上限。

```json
{
  "version": "1.2.0",
  "host": {"min":"0.6.0","before":"1.0.0"},
  "requires": [{"id":"common","min":"1.9.0","before":"2.0.0"}],
  "conflicts": ["legacy_common"]
}
```

只在本次给出的候选中解析，不把已安装或缺失的依赖猜成可用。ID 忽略大小写查重；显式冲突和重复命令/MCP 工具标识会排除双方。缺依赖、版本不符、未知能力、循环或受牵连的依赖项不列入 `load_order`，其余仍按依赖顺序列出。若有不兼容项则 `ok:false`，进程返回非零；检查 `candidates[].reason`。静态预览自身仍不安装或执行任何候选。

## 加载器兼容强制执行与查询

`plugins`（`src/Plugin.wang`）的 `parse_manifest` / `load_plugin` 现在执行同一套兼容规则：校验数值 `major.minor.patch` 版本、`host` 范围、`requires` 依赖范围、`conflicts`、运行时与 API 配对、未知能力和重复贡献。加载器会按插件根目录收集同级候选并协商（声明冲突只需写在一侧也会同时禁用双方），不兼容、重复 ID、依赖缺失/版本不符/受牵连或贡献冲突的扩展单独返回 `E_PLUGIN_INCOMPATIBLE`，其他兼容扩展继续加载，桌面/CLI 不因单个坏扩展整体失效。缺省 `version` 按 `1.0.0` 兼容旧清单。

- `plugin.compatibility_report(dirs)` 返回 `vbuilder.plugin.compat/1`：`host_version`、`load_order`、`load_order_dirs`、`disabled_count`、`ok` 与逐候选 `compatible`/`code`/`reason`、`capabilities`（名称、风险、说明）、`requires`、`conflicts`、命令与 MCP 工具。`plugin.load_plugins(dirs)` 按加载顺序返回可用扩展并附带被禁用候选的失败结果。
- `plugin task` 遇到被兼容规则禁用的插件返回其具体错误码（如 `E_PLUGIN_INCOMPATIBLE`），而不是误报找不到插件。
- 原生 `.wang` 插件任务从独立暂存工作区调用时，会从宿主 CLI 当前源码树复制内核源码（工作区没有 `src/` 时回退到宿主 cwd），因此隔离任务也支持旧/新原生插件与能力检查。

## 语言包维护与热加载生命周期

- `studio template locale` 默认生成完整 `vbuilder.locale/1` 模板；加 `--delta` 只生成标准键中在当前活动语言包缺失或为空的条目（值保留英文源文案），`--from FILE` 以指定语言包/模板为参考生成增量（隐含 `--delta`）；没有缺失键时输出 `strings:{}`，不会伪造完整包。`--delta`/`--from` 仅适用于 locale，keymap/motion 模板维持原行为。
- locale 包可选顶层 `fallback` 字段：单个语言 ID 或 1–16 个 ID 的数组。校验 ID 形状、禁止自引用与重复；安装及刷新时检查引用是否存在（含内置 `en`/`zh-CN` 与已安装语言包）以及跨包回退环。坏包或坏回退边不会替换当前最后一版可用快照，只记入 `invalid`；当前语言按声明链覆盖标签，最终仍回退英文源文案。
- 占位符按有序序列严格比较 `{name}`（名称允许字母、数字、下划线、点和短横线）：数量、名称或顺序不同均报 `different placeholders`；未闭合 `{`、孤立 `}`、空名或非法字符报 `malformed placeholder`。不再把重排后的占位符视为等价。
- 热加载重命名：当前活动的 locale/keymap/motion 包文件在同一刷新中改名为内容相同（或标题相同、或同类型唯一移除+新增）的新 ID 时，保留旧 ID 别名，活动语言/键位跟随新 ID，动作别名保留最后可用状态；之后删除新目标会撤销别名并安全回退（locale→`en`/声明链，keymap→`vbuilder`，动作→首条可用片段）。写到一半、非法 JSON 或语法坏包继续保留上一版可用快照，不需要重启。

## 文件清单

包文件按现有 Studio 安装时的格式化 JSON 比较，目的地为 Studio 配置目录对应子目录；插件按当前工作目录的 `.vbuilder/plugins/<id>/` 比较。插件包括清单、入口、`blenderAddon.templates` 和显式 `files` 列出的额外相对文件。避免重复列入口。仅支持可移植的英文数字、下划线、点和短横线组成的路径段，不接受父目录、隐藏文件、驱动器名、符号链接和 Windows 设备名。清单上限 1 MiB、单个声明文件上限 16 MiB、每个候选来源总计不超过 32 MiB。

`files[].change` 的 create、replace、unchanged 表示假定复制时的差异，不是自动覆盖许可。已有目标需要复核。预览不遍历整棵仓库、不推断 Wang import、不标记删除、不覆盖清单外内容；插件更新仍须单独核对实际来源与文件，不能以此判断代码可安全执行。

## 插件任务隔离与恢复

`plugin task` 在 `.vbuilder/plugin-tasks/` 记录可查询的任务，并在独立工作区 `work-<id>/` 中调用插件：

```powershell
vbuilder-cli plugin task run t1 --plugin parametric_box --command parametric_box.generate --args '{"width":20,"depth":30,"height":40}' --timeout-ms 10000 --key job-1 --json
vbuilder-cli plugin task list --json
vbuilder-cli plugin task status t1 --json
vbuilder-cli plugin task cancel t1 --json
vbuilder-cli plugin task recover --json
```

- 每次调用先写入 queued/running 阶段和截止时间，再只把授权账本带入暂存工作区。插件在暂存工作区通过宿主 `fs:write` 写出的普通文件在成功后才发布到真实工程；`.vbuilder` 路径不参与发布。发布前再次检查取消标记与截止时间，并逐个回读；任一写入失败会恢复已改目标并标记 `rolled_back:true`。
- 插件返回错误、非法结果信封、非法 `result_json`（缺失、非字符串、超过 1 MiB 或含 NUL）、超过截止时间或观察到取消时，不发布任何暂存文件，状态分别为 `failed`/`timed_out`/`canceled`；非法结果使用 `E_PLUGIN_RESULT`。任务在调用前、返回后、发布前以及逐文件提交前检查截止时间；超时优先于成功返回。WASM 超时还受内存/清单 fuel 约束。
- 发布前检查目标必须是普通文件（或不存在）且其父路径必须是目录；冲突目标在写入前返回 `E_PLUGIN_COMMIT`，已覆盖的文件按备份恢复并标记 `rolled_back:true`。中途超时同样回滚已写目标。
- 原生 Wang 子插件硬超时遏制：`timeout_ms > 0` 时宿主不再直接调用子编译器，而是把纯 Wang 生成的监督脚本与参数写入任务沙箱 `.vbuilder/plugin-supervisor/` 并经由 `os.exec` 启动监督进程，把子进程 stdout/stderr 重定向到沙箱文件并按墙钟超时终止。Windows 使用 PATH 上可用的 `powershell.exe`/`powershell`/`pwsh` 运行脚本：`Start-Process -PassThru -RedirectStandardOutput/-RedirectStandardError` + `WaitForExit(timeout_ms)`，超时后 `taskkill /PID ... /T /F` 杀进程树并以 `Kill()` 兜底；macOS/POSIX 使用 `/bin/sh` 在后台启动子进程、轮询 PID，超时 `kill -9`。监督器超时统一以退出码 `124` 返回，`InvokeRes` 映射为 `ok:false` / `E_PLUGIN_TIMEOUT`，`PluginTask` 固定标记 `state:"timed_out"`、不发布任何暂存文件，并忽略超时前的部分 stdout（不当作结果信封）；该次超时不计入崩溃计数（crash 计数与插件状态不变，激活次数递增），避免超过超时阈值即被误禁用。正常结束时按原字节回放子进程 stdout/stderr 并保留退出码，成功/失败结果校验与发布回滚语义不变。
- 平台要求与限制：Windows 需要可启动的 PowerShell（Windows PowerShell 5.1 的 `powershell.exe` 或 PowerShell 7 `pwsh`，无 PowerShell 时无法硬终止）；POSIX 需要 `/bin/sh` 及支持小数秒的 `sleep`。若监督进程本身无法启动（`os.exec` 返回 -1），会回退为直接子进程调用并保留协作式截止检查，此时只能拒绝超时后发布、不能抢占纯 CPU 死循环；若监督器启动但子进程无法创建（退出码 125），按 `E_PLUGIN_RUN` 返回诊断。硬终止只保证监督器直接子进程：Windows 用 `taskkill /T` 清理进程树，POSIX 仅 `kill -9` 该 PID（不保证其派生的进程组/孙进程）。PowerShell 启动有约数百毫秒开销并计入任务墙钟截止（整体超过 `deadline_ms` 仍按超时处理）；子进程输出仍受宿主 `os.exec` 捕获上限约束。监督器文件位于沙箱 `.vbuilder` 下、不参与发布并在调用后清理。
- 原生 Wang 插件仍保留协作式截止检查（请求携带 `deadline_ms`，插件可查 `HostState.expired()`；`eval_script`/`read_file`/`write_file`/`log` 过期返回 `E_PLUGIN_TIMEOUT`），适用于 `timeout_ms` 未启用、监督器不可用回退或插件主动提前退出的情况；它与硬超时监督互为补充。该隔离仍约束宿主能力 API 与任务提交，不把任意 Wang 插件代码当作系统级安全沙箱。
- `idempotency_key` 与插件、命令、参数摘要共同匹配已成功任务时返回 `reused:true` 和原任务结果，不重复执行。相同任务 ID 不允许复用。
- 进程硬中断留下的 running/queued 任务由 `plugin task recover` 标记为 `interrupted`（`E_PLUGIN_INTERRUPTED`）、`rolled_back:true` 且不发布暂存文件；任务目录与暂存区保留供检查。
- CLI 退出码：任务成功 0，其余 1；参数错误响应带 `E_USAGE`。该隔离约束宿主能力 API，不把任意 Wang 插件代码当作系统级安全沙箱。

## 升级与兼容样例

- 旧动作包：`vbuilder.motion/1` 的 4 列关键帧和无 `version`/`fallback` 旧字段继续有效，静态预览按默认版本 `1.0.0` 检查，不需要改写原文件。
- 旧扩展配置：`vbuilder.preferences/0` 可由 `StudioPacks.preferences_migration` 只读预览迁移到 `vbuilder.preferences/1`（保留未知字段、`dry_run:true`、`written:false`），读取时在内存采用旧字段、保存时写为新 schema；`vbuilder.workspace/0` 可用 `StudioAudit.preview_restore` 或 `studio restore FILE --dry-run` 预览，不写偏好或安装扩展。未知高版本（如 `/99`）返回 `E_SCHEMA`、`read_only:true`，原文件字节不变。
- 旧插件清单缺少 `version` 按 `1.0.0` 处理；仍须通过运行时/API/能力/兼容声明校验。
- 取消/超时/发布失败/预览取消：任务不发布暂存文件，发布失败恢复已覆盖目标；旧工程 `project migrate --dry-run`、过期 `--expect-source` 的 `E_CONFLICT`、`studio restore --dry-run` 与未知高版本只读均保持原文件完整。
