# 工程资源索引

`assets index` 对现有 `.vproject` 或工程目录建立一次内存索引；`assets find` 用相同数据筛选。默认不生成任何文件，不递归扫描磁盘，不下载外部模型，不执行 Wang 生成器或插件。脚本使用原有 vbuilder-pipe 求值器提取构建可见部件；没有独立数据库需要迁移。

```powershell
vbuilder-cli assets index examples/game.vproject --limit 100 --json
vbuilder-cli assets find build/Props.vproject --state missing --json
$r = vbuilder-cli assets find build/Props.vproject --type mesh --source prop.vbuilder --name bolt --json | ConvertFrom-Json
$id = $r.resources[0].id
vbuilder-cli assets find build/Props.vproject --uses $id --json
vbuilder-cli assets find build/Props.vproject --used-by $id --json
vbuilder-cli assets find build/Props.vproject --id $id --thumbnail build/bolt.png --json
```

- `--uses ID` 找直接引用该资源的对象；`--used-by ID` 找该对象直接依赖的资源。两方向分别对应每行的 `used_by` 和 `uses`。不把间接依赖展开成直接边。
- `--id`、`--type`、`--state` 完整匹配；`--name`、`--source` 不区分大小写的子串匹配，`--tag` 不区分大小写的完整标签匹配。多个条件取交集。`--offset` 从 0 开始，`--limit` 1–1024，默认 256。
- `--thumbnail` 仅允许 find 唯一命中的一个网格，生成一张 256×256 等轴 PNG。只绘制原始部件，不包含动作、材质槽贴图或工程光照；目标必须是新文件，执行关联美术审核门禁。不提供该选项即关闭缩略图。
- 可在工程 JSON 中添加 `"resourceTags":[{"id":"从索引复制的完整 ID","tags":["hero","metal"]}]`。来源使用工程相对路径，ID 对清单顺序和整体移动稳定；重命名源、部件或改变基材质参数可能产生新 ID。失去目标的标签进入 warnings。

`vbuilder.asset-index/1` 返回 `project_sha256`（仅工程清单）、总数 `total`、命中数 `matched`、`offset`、可选 `next_offset`、`resources` 和 `warnings`。资源类型包括 project、scene、mesh、material、image、rig、motion、clip、reference、review、object、selection、uv、source 与 catalog。条目含 `id/type/name/source/state/tags/uses/used_by/detail`，有可得摘要时含 `sha256`。

**状态说明**：used/unused 仅表示是否有其他已索引资源直接引用它。工程根和仅由外置目录声明的候选资产可为 unused，这不是删除建议。missing 代表缺文件，invalid 代表无法读取、脚本求值失败或相关结构不合法，unresolved 是导入 glTF 留下的外部图片提示，绝不据此打开任何路径。嵌入贴图按已记录摘要合并，工程 PNG 按相对路径合并。索引不是完整的工程、贴图解码、绑定或时间轴正确性检查。

## 交换导入与可重导入 CLI

`assets` 子命令在保留 `index`/`find` 行为的基础上，接入交换格式导入（`ExchangeImport`）与三方差异合并（`ReimportMerge`）。所有子命令支持 `--json`；失败时统一返回 `schema/ok/code/message/errors`，`ok:false` 由 CLI 处理器转为非零退出码。

```powershell
# 能力矩阵（格式/层级/单位/法线/UV/材质/蒙皮/动画/贴图支持情况）
vbuilder-cli assets capabilities --json

# 导入交换格式并输出摘要与完整损失报告
vbuilder-cli assets import build/model.fbx --format fbx --json
vbuilder-cli assets import build/model.usda --mesh-out build/model-out.glb --json
vbuilder-cli assets import build/model.dae -o build/model-out.glb

# 默认输出合并计划；--apply 输出经摘要校验后的合并文档、回执与待映射项
vbuilder-cli assets reimport local.json previous.json incoming.json
vbuilder-cli assets reimport local.json previous.json incoming.json --apply --json
```

### `assets capabilities [--json]`

返回 `vbuilder.exchange.capabilities/1` 能力矩阵，并补充 `ok:true`、`code:""` 与空 `errors` 数组；未知选项返回 `E_USAGE`。

### `assets import FILE [--format fbx|dae|usda|obj|stl|ply|glb|gltf] [--mesh-out NEW.glb|-o NEW.glb] [--json]`

- 未指定 `--format` 时按文件扩展名选择读取器；指定时强制执行对应读取器（文本格式读取文件内容，obj/stl/ply/glb 委托给 `Formats` 的对应静态读取器）。`gltf` 仍按不支持容器返回 `E_EXCHANGE_UNSUPPORTED`。
- 成功结果使用 `vbuilder.exchange.import/1`，顶层字段包含 `schema/ok/code/message/errors/format/tier/unit/unit_scale/up_axis`、`parts`（部件数）、`names`/`part_names`、`vertices`、`triangles`、`normals`、`uv_parts`、`nodes`、`normal_layers`（每层 `part/mapping/count`）、`losses`（`preserved/dropped/dropped_detail/warnings/notes`）、`counts`、`report`（完整损失报告）与 `scene`。
- `--mesh-out NEW.glb`（别名 `-o`）仅在导入成功时通过 `Formats.write_glb` 写出静态网格；目标必须是尚不存在的 `.glb`（否则 `E_EXISTS` / `E_USAGE`，写入失败为 `E_WRITE`）。写出单位为米（导入结果已换算到 vbuilder 模型空间并应用 `unit_scale`，故写出时不再重复缩放），法线由 `Formats` 按面重算，不写出独立的角法线层。
- 失败码：参数/未知格式为 `E_USAGE`；文件缺失 `E_EXCHANGE_IO`；语法/索引错误 `E_EXCHANGE_MALFORMED`；不支持的容器/版本/基元 `E_EXCHANGE_UNSUPPORTED`；超出大小限制 `E_EXCHANGE_LIMIT`。

### `assets reimport LOCAL.json PREVIOUS.json INCOMING.json [--apply] [--json]`

- 三份输入必须是可读的 JSON 对象文件；缺文件、不可读、空文件或 JSON 语法错误返回 `E_INPUT`，未知选项、重复 `--apply`、参数个数不对返回 `E_USAGE`，文档结构/覆写校验失败返回 `E_INVALID`。
- 默认输出合并计划（`schema: vbuilder.reimport-merge/1`、`applied:false`、`ok/ready/digest/inputs/document/receipt/pending/errors`），不会修改输入文件。
- `--apply` 调用 `ReimportMerge.apply` 重算并校验计划摘要，返回 `applied:true` 以及合并后的 `document`、`receipt` 与 `pending`；即使存在待映射项仍会保留本地数据并成功返回，但 `ready:false` 且 `pending` 非空，调用方应先处理映射再发布。

## 静态模型导入前报告与 glTF 场景结构

`project import`（包括 `--dry-run --json`）在保持既有 `vbuilder.project.import/1` 字段的基础上，增加统一导入前报告 `preimport`（`vbuilder.import.report/1`，`import_report` 为同内容别名）并把 `orientation/unit/objects/skeleton/animation/textures/missing_dependencies/will_lose/options` 镜像到顶层。报告列出源朝向与目标 Z-up、单位换算、网格对象与节点/矩阵对应、骨架/动作/贴图计数、缺失 BIN 或图片侧车（含精确文件名）以及将丢失的数据；`--rigid`、`--mesh-only`、`--drop-animation`、`--drop-skeleton`、`--drop-textures`（别名 `--drop-images` / `--allow-missing-images`）、`--drop-cameras` 和 `--keep-hierarchy` 决定处理方式。`BlendProject.preflight(path, options)` 为 agent/CLI 提供同一报告的文件级入口。

- 外置 `.gltf` 可混合内嵌 `data:` buffer 与显式 `--buffers` 相对 `.bin`；外置 PNG/JPEG 必须通过 `--images` 显式授权，校验格式与散列后复制到工程相对 `<name>.textures/`，并在 `meshImport.textures` 和 `meshImport.gltf_scene` 记录材质槽/贴图对应。缺外置贴图默认拒绝并指名文件；显式 `--drop-textures` 可只导入网格。工程清单不保存源绝对路径，整目录移动后仍可打开。
- 静态 GLB/glTF 导入保留 `meshImport.source_scene`：节点父子、局部/世界矩阵、`material_slots`、`material_names`、多图元/多材质 `primitives` 与共享实例 `meshes[].part_instances/instance_nodes/shared`；`meshImport.parts[]` 含 `node/mesh/primitive/material_slot/material_name/source_index` 对应。`BlendProject.reexport_scene(manifest_path, NEW.glb|NEW.gltf)` 用当前可编辑部件与这些来源元数据重建保留节点层级、局部矩阵、材质槽和共享实例引用的 glTF/GLB。
- 详细字段与再导出限制见 [glTF 场景分析、统一导入前报告与可复原来源](gltf-scene.md)。
