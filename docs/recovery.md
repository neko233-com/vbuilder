# 工程恢复与跨窗口同步

## 中断残留诊断

```powershell
vbuilder-cli project recover P.vproject --json
vbuilder-cli project recover P.vproject --apply --json
```

只读扫描工程目录、历史目录与输出目录中的：

- `.vbuilder/history/<hash>/transaction-*.pending.json`：事务提交标记；索引与游标都已指向同一有效修订时归为 `committed_transaction`，只可清理标记；索引存在但游标未前进为 `incomplete_transaction`；无效 JSON/缺失修订为 `corrupt_transaction`。
- `.vbuilder/history/<hash>/log/` 与 `checkpoints/` 下的 `.partial-*` / `.pending*`：历史分段日志或检查点写入中断留下的 `history_log_temp`，报告但不自动删除；`history replay` 只读取命名规范的 segment/checkpoint 文件，因此残片不会污染重放。
- `materialize-*.pending.json`：新目录发布标记；目标目录存在且暂存目录已消失为 `committed_materialization`；仅暂存目录存在为 `pending_materialization`；两者同时存在为 `duplicate_materialization`。
- `dist/.vbuilder/jobs/job-*.json`：`canceled` 与 `timed_out` 保存已验证产物前缀，可用新作业 ID 加 `--continue-from` 显式续作；`staging`/`publishing` 为中断作业，不冒充可续作；还有 `failed_job`、`completed_job` 与取消侧车。
- 工程及输出目录中的 `.partial-<数字>` 与 `.pending-*` 临时项；全部列出但不会自动删除。

`--apply` 只取得与历史写入端相同的本地协议锁，并在删除前重新验证：仅移除已提交事务的意图标记（含日志段/游标切换后遗留的标记）。暂存目录、部分文件、未知残留、作业记录与任何用户文件都保留。清理完成后再次扫描可确认 `committed_transactions=0`。

## 崩溃注入演练

`project recover P --drill temp-write|manifest-switch|log-append [--json]`（API `ProjectRecovery.drill(P, point)`）在工程内部生成确定性的中断残留并立即扫描、清理、复核：

- `temp-write`：模拟交付清单原子写入中断，留下编号 `.partial-<数字>` 暂存文件；原清单不变，扫描识别为临时残留，清理保留该文件与用户文件。
- `manifest-switch`：模拟历史修订索引写入并在游标切换后、删除事务意图前崩溃，留下与当前游标一致的 `transaction-*.pending.json`；扫描归为 `committed_transaction`，`--apply` 清理该标记且保留用户文件。
- `log-append`：模拟分段日志追加中断，在历史 `log/` 下留下 `.partial-<数字>` 残片；扫描归为 `history_log_temp`，清理不删除残片；同时校验 `ProjectHistory.replay` 仍能从检查点/日志重放到当前版本。

演练结果使用 `vbuilder.project.recovery-drill/1`，报告 `point/residual/detected/cleanup_ok/cleaned/user_files_preserved/replay_ok`；不能替换用户文件或把未验证残留当作已提交事务。

## 跨窗口租约与写入声明

`project sync` 用工程旁 `.vbuilder/leases/` 记录窗口会话和单写者声明；GUI、CLI 与其他进程遵守同一协议。

```powershell
vbuilder-cli project sync open P.vproject --window win-a --ttl-ms 30000 --json
vbuilder-cli project sync check P.vproject --window win-a --json
vbuilder-cli project sync claim P.vproject --window win-a --ttl-ms 30000 --json
# 写入并更新文件后释放；令牌来自 claim 返回的 token
vbuilder-cli project sync release P.vproject --window win-a --token TOKEN --json
vbuilder-cli project sync rebase P.vproject --window win-a --json
vbuilder-cli project sync close P.vproject --window win-a --json
```

- `open` 记录当前 `workspace_sha256` 与 `base_revision`；其他窗口可见这些租约。`heartbeat` 续期；过期租约由读取方标记 `expired`，不阻止新写入。
- `check` 比较窗口载入摘要与磁盘摘要：外部改动返回 `E_CONFLICT`/`stale:true`，有活动写入声明时返回 `E_BUSY` 与持有者。不会自动覆盖或丢异动。
- `claim` 在注册表锁内重读磁盘摘要，只有与窗口基线一致且无其他活动声明时发放令牌；基线过期返回 `E_CONFLICT`，其他窗口占用返回 `E_BUSY`。`claim` 不修改源文件，发布端仍需使用不覆盖写入和版本校验。
- `rebase` 只把当前窗口基线更新为磁盘摘要，用于人工审阅或三方合并后继续；`close` 移除本窗口租约及其仍持有的声明。
- 该协议只协调遵守同一实现的写入端，不是跨文件系统事务或硬件断电保证；真实崩溃与双窗口压力仍需最终验收。
