# 体素合并与几何诊断

`geometry` 读取 `.vbuilder` 或 `.vproject` 当前场景的命名部件，使用工程的绑定、表情和动作姿态。坐标、厚度、间隙均用原模型单位 `unit`，不使用导出缩放。以下例子假定场景中有对应部件，使用 PowerShell 7。

## 合并粗坯

```powershell
$r = vbuilder-cli geometry remesh build/draft.vbuilder --part body --part neck --grid 40 --dry-run --json | ConvertFrom-Json
if ($r.ok) {
    vbuilder-cli geometry remesh build/draft.vbuilder --part body --part neck --grid 40 --expect-source $r.revision_sha256 -o build/sculpt.vbuilder --json
}
```

选 1–64 个各自连通、封闭、无退化面且朝外的实体；用 `--frame N` 指定静态快照帧，默认 0。按联合包围盒最长轴划分 `--grid 16..96`（默认 40），体素中心通过 BVH 奇偶射线确定各实体内外，取占据并集，在补空边界的网格上以共享顶点的四面体剖分生成单壳表面。若部件完全漏采、输出不连通或无法生成闭合曲面则拒绝。采样会抹去比格距小的特征，也可能跨越很窄的间隙。需要保留尺寸精度或局部细节时不要替代精确布尔运算。

`--dry-run` 不写文件，仍执行重建和脚本回读。正式写入必须指定输入的 `revision_sha256` 并选择不存在的 .vbuilder 路径。两种模式都返回 `sources[].samples`、`spacing`（格距）、`occupied`（占据单元数）、`vertices`、`triangles`、`volume` 和新脚本的 `source_sha256`。最多输入 100 万三角形、执行 800 万次单元内外查询、输出 20 万三角形。新脚本只含单一 `remesh` 部件，可继续编辑；它不继承原索引、材质槽、UV、绑定、形态键、动作或过程历史。输入不改写。

## 穿插、间隙和厚度

```powershell
vbuilder-cli geometry clearance build/actor.vproject --part jacket --against torso --min-gap 0.5 --first 0 --last 48 --step 2 --json
vbuilder-cli geometry thickness build/draft.vbuilder --part body --min-thickness 1.2 --json
```

- `clearance` 需要两个不同部件。双树剪枝后计算三角形距离，考虑顶点投影、边与边最近点以及边穿过另一三角形。两面距离不大于 1e-9 时计为接触，或距离严格小于 `--min-gap` 时报告间隙不足。开放曲面仅参与表面距离检测；对闭合实体还检查另一部件的顶点是否落在内部，避免完全包覆时漏报。发现内部顶点时，`min_distance` 为最深采样顶点到表面的距离取负，实际最近表面距离另见 `frames[].surface_distance`。它不是精确的最小分离平移量。
- `thickness` 从闭合朝外实体每个面心沿反法线发射射线，取首个相对表面的距离。小于 `--min-thickness` 报告不足。此项是面心采样，不能保证找出局部最薄点。
- 阈值默认为 0。两个命令都支持 `--expect-source REV`，默认从第 0 帧到动作末帧，静态场景仅第 0 帧。步长默认为 1；即使步长未整除区间，也包含末帧。这只检测离散采样帧，不能保证帧间无碰撞。任务最多 1024 帧、累计 1600 万个场景顶点、800 万次三角形对或面心检测。

返回 `vbuilder.geometry/1`。`ok` 代表执行成功，**是否满足要求请读取 `passed`**。逐帧结果中 `violations` 统计未达阈值或接触的面或面对应次数，不是碰撞区域数。间隙检测还返回 `contacts` 与 `inside_vertices`，内部顶点会独立导致失败。按有符号最小距离选取 `worst_frame`，相同时优先违规更多者。该帧的 `nearest` 及最多 128 个 `examples` 包含从 0 开始的 `face`、`other_face`，对应的 `point`、`other_point` 与 `distance`。若检测到包含关系，`deepest_vertex` 给出内部点所属部件、顶点、坐标和深度。

## 自相交与线性形变扫掠

`geometry self FILE --part NAME [--first N --last N --step N --substeps N --limit N]` 检查单件网格中不共享顶点的三角形对是否相交，忽略共享顶点的接缝。各帧需要相同的顶点数与三角形索引序列。索引越界、采样处的退化面或面对预算超限都会报错。

`--substeps` 为 0 或 1 时只检查输入帧。默认值 2 会同时检查中点，最大值 64 会检查 63 个等分点。如果整段采样均未发现相交，还会按顶点线性运动检查帧间接触。检测先排除扫掠包围盒不相交的面对，再求顶点与面、边与边的共面时刻，持续共面的情况按点与边共线的时刻复查。这可捕捉短暂穿透和相切。

任一命中都会使 `passed` 为假。常规采样的 `collisions` 显示命中数和最多 64 个面对样例。帧间补查每段只报告按面编号找到的第一对，`frame` 是区间末帧的采样序号，`fraction` 是此面对的接触比例，`substep` 是所在子区间的左端序号。它不代表全网格最早接触时间。检测采用浮点容差和两帧之间的线性插值，不会重建骨骼的弧线运动或改变布料模拟。

## 带孔面、重拓扑草稿、分支缝合与局部重算

以下四个文件驱动子命令共用 `vbuilder.geometry/1` 结果外壳，均接受全局 `--json` 标志（仅影响 CLI 是否紧凑输出，不改变 JSON 字段）。成功返回 `schema:"vbuilder.geometry/1","ok":true`；参数错误返回 `code:"E_USAGE"`，文件读取/JSON 语法/规格解析错误返回 `code:"E_INPUT"`（文件不存在时 retopo 参考文件可能返回读取错误码），执行失败返回 `code:"E_GEOMETRY"` 等，`ok` 为 `false` 时 CLI 以非零状态退出。这些子命令不改写输入；原有 `remesh|clearance|thickness|self` 行为保持不变。

### 带孔平面多边形 `geometry holes`

```powershell
vbuilder-cli geometry holes build/plate.json [--fix] --json
```

`FILE.json` 必须为 `.json`，内容遵循 `PolyHoles.parse`（见 `docs/poly-holes.md`）：必填 `outer`，可选 `holes` 数组与 `normal`；每个环可为点数组或 `{"points":[...],"closed":true}`。默认按严格朝向校验：在给定/推导法向下外环逆时针、每个洞顺时针；朝向错误时返回 `ok:false,code:"E_INPUT",detail:"orientation"`。传入 `--fix` 会反转错误朝向的环并继续，回执中 `fix:true` 且 `report.reversed_outer` / `report.reversed_holes` 记录修正。解析错误（结构、闭合、退化、自相交、不共面、包含/交叉/嵌套、净面积非正）返回 `ok:false,code:"E_INPUT"`，`message` 为模块错误文本，`detail` 为 `PolyHoles` 错误码（如 `malformed`、`closure`、`degenerate`、`orientation`、`coplanar`、`containment`、`hole_crossing`、`hole_nested`、`area`）。

成功结果字段：`report`（含 `ok`、`orientation_ok`、`outer_ccw`、`holes_cw`、`reversed_outer`、`reversed_holes`、`face`、`areas`）、顶层 `areas`（`normal`、`outer_signed`、`outer_area`、`holes_signed`、`holes_area`、`holes_total`、`net_signed`、`net_area`）、`face` 统计（`outer_points`、`hole_count`、`hole_points`、`total_points`、`normal`）、`vertices`、`triangles`（数量）、`triangle_indices`（按输出顺序的 `[a,b,c]` 数组）以及 `mesh`（`AgentDoc.diagnostics` 拓扑/包围盒统计；三角化后的平面开放曲面）。

### 重拓扑草稿构建 `geometry retopo`

```powershell
vbuilder-cli geometry retopo build/draft.json --reference build/actor.vbuilder --part body -o build/retopo.vbuilder --json
vbuilder-cli geometry retopo build/draft.json --json
```

`DRAFT.json` 必须为 `.json` 且是 `RetopoDraft.save()` 产生的 `vbuilder.retopo-draft/1` 文档；命令用 `RetopoDraft.reopen` 完整校验后调用 `build_mesh`。`--reference` 可省略；提供时必须是 `.vbuilder` 文件，加载活动场景后：只有一个部件时自动选用，多个部件时必须用 `--part NAME` 指定（未知部件返回 `E_INPUT`，场景有多个部件但未指定返回 `E_USAGE`）。参考网格用于按最近面法向投票统一输出绕向并复制材质（草稿配置了 `uv_axis` 时同时输出平面 UV）；省略参考时使用模块的确定性质心回退。`-o NEW.vbuilder` 可选，必须指向尚不存在的 `.vbuilder`（存在返回 `E_EXISTS`）；写入前生成内嵌 `mesh_snapshot` 的单部件脚本并回读校验网格哈希，单位使用参考文档的单位（无参考时为 `mm`），部件名为 `retopo`。写入失败返回 `E_WRITE`。

成功结果字段：`points`、`edges`、`faces`、`vertices`、`triangles`、`unit`、`reference`（`used`，以及使用时 `path`、`part`、`vertices`、`triangles`、`unit`）、`mesh`（诊断统计）以及写入时的 `output`。畸形 JSON、错误 schema、无效草稿（含无面草稿）返回 `E_INPUT`。

### 分支缝合 `geometry branch`

```powershell
vbuilder-cli geometry branch build/seams.json --json
```

`SPEC.json` 必须为 `.json`，内容为 `BranchTopology.parse_spec` 接受的紧凑规格（`schema` 可选，提供时必须为 `vbuilder.branch-spec/1`）：

```json
{
  "schema": "vbuilder.branch-spec/1",
  "allow_open": false,
  "shells": [
    {
      "name": "lower",
      "layer": "body",
      "rings": [
        {"cx": 0, "cy": 0, "z": 0, "rx": 0.5, "ry": 0.5, "n": 6},
        {"cx": 0, "cy": 0, "z": 1, "rx": 0.5, "ry": 0.5, "n": 6}
      ],
      "cap_start": true,
      "cap_end": false
    }
  ],
  "seams": [
    {"a_shell": "lower", "a_loop": 0, "b_shell": "upper", "b_loop": 0, "samples": 0, "rows": 1}
  ]
}
```

- `shells` 为 1–64 个壳体；`name`/`layer` 为非空标签且 `name` 唯一。`rings` 为 2–64 个同心环参数（`cx`/`cy`/`z` 默认 0，`rx`/`ry` 为正数，`n` 为 3–256 的整数且同一壳体所有环 `n` 相同），用 `make_ring` 生成并以 `loft` 放样；`cap_start`/`cap_end` 默认 `false`，不封口的端部成为边界环（封闭两端则得到无边界壳体）。
- `seams` 可选，最多 256 条；`a_shell`/`b_shell` 为壳体名，`a_loop`/`b_loop` 为该壳体边界环的 0 起始序号（与 `BranchTopology.analyze` 的环顺序一致），`samples` 默认 0（0–1024），`rows` 默认 1（1–16）。
- 未知字段、类型错误、越界数量或未知壳体名返回 `ok:false,code:"E_INPUT"`。规格解析成功后调用 `BranchTopology.stitch`：缝合或流形校验失败返回 `ok:false,code:"E_GEOMETRY"`，并保留部分结果与 `error`/`message`；成功返回 `shell_count`、`layer_count`、`loop_count`、`sewn_loops`、`seam_count`、`added_vertices`、`added_triangles`、`vertices`、`triangles`、`components`、`boundary_edges`、`non_manifold_edges`、`inconsistent_edges`、`watertight`、`outward`、`signed_volume`、`volume`、`layers[]`（含每层统计与 `mesh` 诊断）和 `seams[]`（原始/采样环顶点数、对齐、周长、新增三角形等）。该命令只做拓扑缝合，不检查自相交或碰撞，详见 `docs/branch-topology.md`。

### 局部重算事务 `geometry rebuild`

`prior.json` 与 `candidate.json` 分别按 UTF-8 字节计量，每份上限 256 MiB。`geometry retopo` 的草稿使用相同上限。局部重算的 `request.json` 仍限 16,000,000 个字符。

```powershell
vbuilder-cli geometry rebuild build/prior.json build/candidate.json build/request.json --json
```

三个参数必须为 `.json` 文件；命令读取并解析后直接调用 `PartRebuild.transaction(prior,candidate,request)` 并原样输出其 JSON（`schema:"vbuilder.part-rebuild/1"`）。成功回执包含 `status`（`applied`/`noop`）、`digest`、`snapshot`/`document` 与逐字节保持检查；语义错误由事务返回 `ok:false` 及 `E_INVALID`/`E_MISSING_PART`/`E_STRUCTURE`/`E_NEEDS_APPROVAL`/`E_INTEGRITY`。命令行参数不符合 3 个输入或扩展名不是 `.json` 时返回几何外壳的 `E_USAGE`；JSON 读取或语法错误返回 `E_INPUT`。详见 `docs/part-rebuild.md`。


## 重拓扑吸附、对称投射、穿透限制与高低模对应（VB-136 扩展）

`geometry retopo` 在保留既有 `DRAFT.json` 校验、参考场景选件、绕向/UV/材质与 `-o NEW.vbuilder` 内嵌 `mesh_snapshot` 回放流程的基础上，增加对称平面与穿透带选项，并将每个低模点对应到高模参考面的元数据写入草稿 JSON 与输出快照：

```powershell
vbuilder-cli geometry retopo build/draft.json --reference build/actor.vbuilder --part body `
  --offset 0 --inside-tolerance 0.04 --outside-tolerance 0.08 `
  --symmetry-axis x --symmetry-origin 0 --symmetry-tolerance 0.05 `
  -o build/retopo.vbuilder --json
```

- 草稿选项新增 `inside_tolerance`（默认 `0.0`，允许的最大参考面内侧穿透深度）与 `outside_tolerance`（默认 `1e9`，允许的最大参考面外侧高度）；`offset` 为沿参考面法向的有符号偏移（正值向外、负值向内）。这些值既可由 `RetopoDraft.configure` / `add_point` 设置，也可用上述 CLI 标志覆盖校验；标志值非法、重复或缺失返回 `E_USAGE`，覆盖后与已存对应关系冲突返回 `E_INPUT`。
- `RetopoDraft.add_point` 先将请求偏移夹到 `[-inside_tolerance, +outside_tolerance]`（大负偏移不会穿模到参考体另一侧），再加上参考面法向偏移；若配置 `symmetry_axis` 且轴坐标在 `symmetry_tolerance` 内，则精确投影到 `symmetry_origin`；随后按最近面法向有符号距离（外正内负）把点夹回允许带，并保持对称平面约束。无法同时满足时拒绝且不修改草稿。`PointResult` 增加 `face`、`signed_distance`、`symmetry_projected`、`clamped`、`penetration_clamped`、`outside_clamped`。
- 草稿首次成功吸附时记录参考身份（`name`、`vertices`、`triangles`、`sha256 = SHA-256(MeshSnapshot.encode(ref, 1))`）；每个点按 ID 顺序记录 `vbuilder.retopo-correspondence/1` 对应行（参考面/三顶点、重心权重、参考位置/法向、原始偏差/偏移、最终有符号距离、对称投影与夹紧标记）。`save()` 将 `reference` 与 `correspondence` 写入 `vbuilder.retopo-draft/1`，`reopen()` 完整校验并在无对应元数据的旧草稿上保持兼容。`build_mesh(ref)` 在提供非空参考时校验参考指纹，不匹配返回 `reference mesh does not match draft correspondence`，成功结果的 `EmitResult.correspondence` / `correspondence_sha256` 携带同一元数据。
- 写入 `NEW.vbuilder` 时仍生成并回读校验单部件 `retopo` 脚本（`mesh_snapshot` 哈希一致），同时附加惰性注释行 `#@retopo1 <correspondence_sha256> <hex(Json(Stringify(correspondence)))>`；`RetopoDraft.snapshot_correspondence(text)` 可提取并校验该记录。CLI 成功结果除既有字段外返回 `options`、`correspondence`、`correspondence_sha256`、`symmetry`（`correspondence.symmetry` 别名）与 `penetration`（`correspondence.limits` 别名）。参考缺失/选件错误/多部件未指定 `--part`、畸形草稿/对应关系、参考指纹不匹配等仍按原有 `E_READ`/`E_USAGE`/`E_INPUT`/`E_EXISTS` 规则失败。
- 本扩展只做局部最近面有符号距离带与对称平面约束，不是全局连续碰撞/自相交求解，也不自动镜像另一侧拓扑；几何极限与字段详见 `docs/retopo-draft.md`。`tests/retopo_chain.test.wang`（4 个原生测试）覆盖高模球面吸附与对称四边面、穿透/外侧夹紧、对应元数据 save/reopen/build 与快照提取、CLI 标志及畸形/参考错误。


## 诊断输入预检（定向 stock0 验收 · 2027-01-01）

`Diagnostics.preflight(mesh)` 是纯 Wang 数据层的输入预检，返回空字符串表示可以执行原有焊接拓扑诊断；非空字符串具体说明坐标数组长度不一致、三角形索引数组不完整、非有限坐标、焊接量化超出 int64 可表示范围或索引越界。检查先于顶点访问、焊接量化转换及几何计算；不修改网格。接受的有效输入仍按原来的焊接精度、拓扑与几何公式计算。

`Diagnostics.diagnose(mesh).input_error` 非空时，几何统计尚未计算；此时 `finite=false` 表示输入未通过诊断预检，而不是断言每个坐标都是非有限值，`watertight=false` 也不是开放曲面的结论。不得把未计算的零值当作面积、体积或边数结果。命名拓扑 profile 直接返回失败和该输入原因，不进入后续面审计；警告汇总记录 `W_MESH_INPUT`，不把无效输入当作一个开放网格或参与相邻部件间隙计算。单独调用旧有低层 `audit_faces`、`closed_components`、`mesh_hash` 或 Core 统计仍须由调用者确保输入有效；此项不是整套 CLI、导入发布或所有调用路径的异常安全保证。

实际证据：官方 Wang 1.1.0、macOS arm64、`CWANG=0`，直接测试模块 `tests/diagnostics_input.test.wang`（不经 AgentPublish）。所有权严格检查 87 函数 / 3 模块 / 0 诊断；新增 4 例在 Source、WBC、native 各 4/4 通过，共 12/12，无 unsupported，四次命令 stderr 均空，独立临时目录已清理。小四面体验证 4 顶点、4 面、6 边、1 连通分量及解析面积/体积；合成 NaN、正负无穷、有限超范围、数组长度/尾索引/越界、输入警告等均按预期拒绝。未重跑旧套件；未验证整套原生 CLI、Agent 工程发布、GPU、Windows 或其他平台。


## 刚体碰撞网格的事务式挂接（定向 stock0 验收 · 2027-01-01）

刚体数据层的 `RigidBody.Body.attach` 与 `convex` 在提交前先检查每个输入部件的独立坐标数组和三角形索引；禁止无效局部索引在拼接偏移后意外指向其他部件的顶点。总顶点/三角形预算使用 int64 累加，拒绝非有限缩放、缩放后非有限坐标、超出原有模拟范围以及不可用的法线计算。通过后在分离的候选网格上执行原有缩放、BVH、动态凸体质心与惯性张量计算；只有完整成功后才更新刚体的碰撞网格、BVH、范围和必要的质心/惯性状态。未通过时原刚体不发生部分挂接，调用者可修复输入后在同一对象重试，源网格不改写。已成功挂接的对象仍不允许直接再次挂接。此处不增加凹体分解、GPU 物理或实时模拟能力。

实际证据：官方 Wang 1.1.0、macOS arm64、`CWANG=0`；直接模块 `tests/rigid_attach_transaction.test.wang` 严格所有权检查 212 函数 / 9 模块 / 0 诊断；新增 3 例 Source、WBC、native 各 3/3 通过，共 9/9，无 unsupported，四次命令 stderr 均为空且独立临时目录已清理。实际覆盖负索引/跨部件越界、缩放与范围晚期失败、退化三角形、非有限缩放/坐标、薄体/开放动态网格失败后的同对象重试，以及合法缩放、BVH、四面体质心和平移后的完整惯性响应。未重跑旧测试，未验证整套 CLI、发布锁、真实物理场景/求解器、GPU、Windows 或其他平台。


## 动画三角面 BVH 的无副作用输入拒绝（定向 stock0 验收 · 2027-01-01）

`BvhT.refit(mesh)` 仍只更新已有树的节点包围盒，保持已有三角形索引、分叶顺序和拓扑。更新前先核对 XYZ 数组长度一致、全部原三角形索引逐项相同且没有越界、每个被引用顶点的坐标在原有包围盒哨兵域 `[-1e300,1e300]` 内且非 NaN。拒绝时返回 false，在写入第一个叶包围盒前完成检查，旧树保持不变；调用者可修复数据并重试。该预检不分配额外数组，不要求无关的未引用顶点坐标有效，不改变原有分叶/合并算法，也未扩展点 BVH 的 refit 语义。此项仅覆盖由有效三角形网格建立的树的 refit，未改变 `build`、`build_points`、通过公开字段伪造树或其他调用者的失败后重建策略，不能理解为整个网格导入或动画系统的全面安全保证。

实际证据：官方 Wang 1.1.0、macOS arm64、`CWANG=0`，直接模块 `tests/bvh_refit_input.test.wang`；初次严格检查仅因新夹具借用参数写入而拒绝，没有测试执行。将原有平移写入原样移到拥有网格的测试调用者后，产品源不变，严格 108 函数 / 4 模块 / 0 诊断；新增 3 例 Source、WBC、native 各 3/3，通过 9/9，0 unsupported，四次 stderr 为空，独立临时目录已清理。多叶树晚期 NaN / 无穷、数组缺项、不同索引及哨兵域外输入拒绝后旧包围盒逐项不变；合法平移后的所有节点包围盒与重新构建完全一致，未引用 NaN 顶点仍不影响 refit。未重跑旧测试、未验证整套 CLI、碰撞/渲染或其他平台。

## Open surface solidification (direct geometry API)

`OpenSolidify.solidify(mesh, lower, upper)` is an opt-in, geometry-only typed API for a single consistently oriented indexed open surface. Offsets are signed scene units (`-10000 <= lower <= 0 <= upper <= 10000`, total thickness greater than 0.000001). It offsets along area-weighted vertex normals, reverses the back triangles, and stitches the directed boundary edges without welding vertices. One connected component, complete incident vertex fans and simple boundary degrees are required; nonmanifold edges, misoriented faces, unused vertices, and malformed/nonfinite geometry fail. Limits are 65,536 vertices and 131,072 triangles; absolute input coordinates are limited to 1,000,000. Input triangle cross-product length must exceed 0.000000000001 in squared scene units. The result reports the detached mesh, error, boundary-edge count and signed volume. Offset face inversion/collapse, collapsed stitches and nonpositive signed volume refuse the result rather than partially modifying the input.

The original per-mesh material and PBR data are copied. This initial profile refuses any corner UV layer (including inconsistent UV buffers); document-level rig/morph/skin/layer data are not inputs and no document adapter or textured-panel transfer is provided. It does not solve self-intersections, collisions or physical fit; positive signed volume alone is not that proof. Existing closed-shell `hollow` behavior is unchanged.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0` evidence: strict ownership 95 functions/4 modules, zero diagnostics, three focused tests each in Source, WBC and native (9/9). The synthetic flat 2×3 panel with offsets −0.25/+0.5 produced 8 vertices, 12 triangles, 4 stitched edges and volume 4.5; independent mesh diagnostics confirmed closure and winding. The bent panel retained 0.3 offset separation; malformed geometry, orientation/fan, UV and offset controls refused. Initial strict parsing failed on the fixture JSON literal only; corrected raw string syntax preserved the tested bytes and all assertions. No full CLI, GUI, publication, renderer or user assets were tested. UV transfer and side-strip seams are a separate future profile.

### Explicit single-boundary UV profile

Use the separate `OpenSolidifyUv.solidify(mesh, lower, upper, u0, v0, u1, v1)` only for one open, oriented indexed surface with one directed boundary loop and a complete finite source corner UV layer. It retains the geometry-only validation and bounds through an owned geometry copy, preserving the original material/PBR. The existing geometry-only API still refuses UV and is unchanged.

The caller explicitly supplies a side-strip UV rectangle with positive extent, strictly outside the entire source UV axis-aligned bounding box (touching refuses). Source and rectangle UV coordinates must be finite and at most 1,000,000 in absolute value. Front triangles keep exact original corner UVs; reversed back triangles reorder those same original corners, deliberately sharing the source chart. Side strips follow original boundary arclength, start at the lowest original boundary vertex ID, and map upper/lower sides to v1/v0. The seam's adjacent edges terminate at exact u1 and start at exact u0, respectively. This is explicit chart reuse, not atlas packing or a source-chart overlap validator. The result reports the seam vertex, original boundary length, boundary edge count, signed volume, mesh and error. Multiple boundary loops, incomplete/nonfinite UV, a collapsed side U span, or a touching/overlapping rectangle refuse without editing the input. Document-level attributes, self-intersection, collisions and physical fitting remain outside scope.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0`: strict ownership 79 functions/4 modules, zero diagnostics; three synthetic tests each in Source, WBC and native (9/9). The rectangular panel verified all 36 output UV corners, asymmetrically authored source corner rows, a 10-unit boundary and the exact seam/side rectangle. Invalid UV/rect controls refused atomically. The connected square annulus passed geometry-only thickening with eight boundary edges but refused the UV profile's two-loop input. The full CLI, publisher, GUI, renderer and document integration were not tested; no user assets were involved.

### Explicit multi-boundary UV profile

`OpenSolidifyMultiUv.solidify(mesh, lower, upper, charts)` adds an opt-in multi-loop profile for cuffs, necklines and other open-panel boundaries. Supply 1–64 `chart(seam, u0, v0, u1, v1)` rows keyed by each real directed boundary loop's lowest original vertex ID. Exactly one rectangle per loop is required. Every rectangle must have finite positive extent, strictly outside the source corner UV bounding box and strictly separated from all other rectangles. Touching, overlapping, duplicate, missing or unused chart rows refuse. The old geometry-only and single-boundary UV APIs remain unchanged.

The same geometry validation and finite/extent limits apply. The original front/back corner chart is copied exactly with reversed back winding; each side strip follows its own source boundary arclength, with exact seam endpoints and upper/lower V. Loop reports are returned in ascending seam ID order independent of chart submission order. No automatic atlas packing, source-chart overlap test, physical fit, collision or document attribute mapping is provided.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0`: strict ownership 88 functions/5 modules, zero diagnostics; three synthetic tests each in Source, WBC and native (9/9). A square annulus produced outer/inner boundary lengths 16/8, eight stitched edges, signed volume 3.6 and all 96 verified output UV corners. The two charts were supplied in reverse report order. Missing/duplicate/touching/extra chart controls refused and the new one-loop case matched the previous single profile's vertices, triangles, UV corners, volume and counts exactly. No full CLI, publisher, GUI, renderer or user assets were tested.

### Modeling script entry

The verified geometry-only profile is available in vbuilder-pipe as explicit `open_panel(width, height)` and `solidify_open(lower, upper)`. The first creates a two-triangle rectangle from (0,0,0) to (width,height,0), oriented +Z with no UVs. Dimensions must be finite, positive, at most 1,000,000 scene units, and their product must exceed 1e-12. The latter calls the bounded geometry proof described above, with required signed offsets. It refuses UVs and returns `E_VALUE` on invalid geometry instead of falling back silently. The legacy closed `hollow` / `solidify` spellings are unchanged. For example:

```text
open_panel(2,3) |> solidify_open(lower=-0.25,upper=0.5) |> check(watertight)
```

Actual Apple ARM64 Wang 1.1.0 `CWANG=0` production `Script.eval_script` direct fixture: strict ownership 1230 functions/50 modules, zero diagnostics, three selected Source tests all passed. Pipeline/direct expressions produced identical 8 vertices and 12 triangles with signed volume 4.5; the previous closed aliases remained identical and invalid arguments, existing closed geometry and UV-bearing panel refused. No full CLI, native/WBC integration, GUI, renderer, publication or document attribute transfer was tested.

### UV modeling script entry

`solidify_open_uv(lower, upper, charts=[(seam,u0,v0,u1,v1),...])` explicitly opts into the multi-boundary UV geometry profile. The `charts` keyword is required and admits 1–64 numeric five-tuples; each seam must be an integer original vertex ID in range. The same exact loop coverage, caller rectangles, per-loop arclength and source/rectangle separation checks apply. The script does not infer charts, pack UVs, or transfer document attributes. Geometry-only `solidify_open` still refuses UV. A panel can be authored, unwrapped and thickened entirely within the modeling script:

```text
open_panel(2,3) |> uv() |> solidify_open_uv(-0.25,0.5,charts=[(0,2,3,3,4)]) |> check(watertight)
```

Actual Apple ARM64 Wang 1.1.0 `CWANG=0` production `Script.eval_script`: strict ownership 1240 functions/51 modules, zero diagnostics, three selected Source tests passed. A panel preserved source front/back corner rows and produced 36 UV corners; a genuine synthetic embedded VBM mesh snapshot with verified script SHA identity carried an annulus through the actual two-chart script, matching all 96 UV corners and triangle/vertex rows against the direct profile and producing volume 3.6. Missing, malformed, duplicate and incompatible chart/UV controls refused. The previous geometry-only refusal remains. No full CLI, integration native/WBC, publisher, GUI, renderer, or document attribute transfer was tested.

### Authored polygon panel outlines

`open_polygon(points, holes=[])` constructs a planar, open +Z-oriented mesh from explicit XY pairs. Each loop has 3–256 points; at most 16 holes and 512 points total. Coordinates must be finite and within ±1,000,000 scene units. Outer points must be CCW and each hole CW, without repeated closing endpoints. The existing PolyHoles validation/triangulation handles concavity and holes and refuses crossing/touching/invalid loops without changing orientation. Declared vertex IDs are retained exactly in outer-then-hole input order; any kernel vertex removal or reordering refuses. The new constructor has no UVs. Use the existing `uv()` and explicit solidification operations when needed. The old closed `polygon` and `extrude` operators are unchanged.

```text
open_polygon([(0,0),(3,0),(3,1),(1,1),(1,3),(0,3)]) |> solidify_open(-0.2,0.3) |> check(watertight)
open_polygon(points=[(0,0),(4,0),(4,4),(0,4)],holes=[[(1,1),(1,3),(3,3),(3,1)]]) |> uv() |> solidify_open_uv(-0.1,0.2,charts=[(0,2,3,3,4),(4,4,5,6,6)]) |> check(watertight)
```

Actual Apple ARM64 Wang 1.1.0 `CWANG=0` production `Script.eval_script`: strict ownership 1241 functions/51 modules, zero diagnostics and three selected Source tests passed. The concave L outline yielded area 5 and solid signed volume 2.5. The authored annulus yielded area 12, a two-chart thickened mesh with 16 vertices/32 triangles/96 UV corners and signed volume 3.6, preserving front/back source UV corners. Wrong outer/hole orientation, crossing/touching, repeated endpoint, out-of-range and malformed coordinate controls refused. No full CLI, native/WBC integration, renderer, GUI, publication, document transfer or user assets were tested.

## Signed planar outline allowance (direct geometry API)

`PlanarAllowance.apply(outer, holes, distance, miter_limit)` computes a material-side offset in the XY plane while retaining the listed vertex IDs. Supply an outer CCW loop and CW holes with no repeated closing endpoint. Coordinates must be finite, z=0 and within ±1,000,000 scene units. Limits: 3–256 points per loop, at most 16 holes and 512 points total. Signed distance has magnitude 0.000001–10,000 scene units; positive moves to the material's right-hand side (outer expands, holes shrink), negative does the reverse. Miter ratio limit is 1–16.

The algorithm intersects adjacent offset support lines, checks miter, local edge reversal/collapse, parallel precision and signed offset distance, then uses existing PolyHoles validation and triangulation with strict endpoint nesting, unchanged vertex IDs and area direction. It refuses an invalid result without editing the source, rather than repairing crossings, changing hole count or beveling an acute corner. It reports original/result area and maximum miter ratio alongside the detached face and open mesh. These checks concern the two endpoint outlines, not every intermediate offset during a sweep; there is no physical fabric, seam sewing, collision, document attribute or automatic pattern-fit claim.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0`: strict ownership 168 functions/7 modules, zero diagnostics; three synthetic tests each in Source, WBC and native (9/9). A 2×3 rectangle at signed ±0.25 produced exact areas 8.75 and 3.75; a concave L expanded to 8.25, and a square annulus expanded/contracted to 18/6 while preserving outer/hole vertex IDs. Miter, collapsed hole edge, invalid nesting, winding, repeated endpoint and invalid coordinate cases refused. This is a direct geometry API only; script integration, full CLI, publication, renderer, GUI and document integration were not tested.

### Modeling script allowance entry

`open_polygon_allowance(points, distance, max_miter=..., holes=[])` is a separate standalone modeling constructor, using the same explicit XY loop limits and orientation as `open_polygon` and the signed typed allowance proof above. Distance and the `max_miter` keyword are both required. An invalid offset, unfit miter, changed topology, malformed loop or explicit argument error fails instead of silently producing a different pattern. The ordinary `open_polygon` remains unchanged.

```text
open_polygon_allowance([(0,0),(2,0),(2,3),(0,3)],0.25,max_miter=2) |> solidify_open(-0.2,0.3) |> check(watertight)
open_polygon_allowance(points=[(0,0),(4,0),(4,4),(0,4)],holes=[[(1,1),(1,3),(3,3),(3,1)]],distance=0.25,max_miter=2) |> uv() |> solidify_open_uv(-0.1,0.2,charts=[(0,2,3,3,4),(4,4,5,6,6)]) |> check(watertight)
```

Actual Apple ARM64 Wang 1.1.0 `CWANG=0` production `Script.eval_script`: strict ownership 1248 functions/52 modules, zero diagnostics and three selected Source tests passed. The 2×3 rectangle generated area 8.75 or 3.75 for signed ±0.25, and solid signed volume 4.375. The authored holed allowance produced area 18 and the two-loop UV-solidified result 16 vertices/32 triangles/96 UV corners and signed volume 5.4, retaining the front/back UV rows. Missing/duplicate arguments, invalid miter and collapsed hole refused. No integration native/WBC, full CLI, publisher, document transfer, GUI, renderer, physics, or user assets were tested.

## Open sleeve/cuff loft (modeling script and geometry helper)

`open_loft(rings,uv=true)` (or explicit `uv=false`) creates an uncapped side surface from equal-count, caller-corresponded horizontal XYZ rings. The underlying typed `OpenLoft.build` validates 2–32 rings of 3–128 vertices each, finite coordinates within ±1,000,000, strictly increasing ring heights, simple CCW XY boundaries and stable vertex order. It rejects opposing corresponding edges and degenerate side triangles before return. The existing uncapped BranchTopology side kernel is used without changing its established behavior. Vertices are listed in ring order; bottom/top boundary seams are the first vertex IDs of their rings. No cap, automatic correspondence, twist correction, global intersection check or physical garment fit is inferred.

When UVs are enabled, each horizontal ring uses its own normalized perimeter arclength for U, with a seam at ring vertex zero (exact U=0/1), and V follows normalized authored height. Degenerate UV spans refuse. This gives an explicit side chart, not automatic atlas packing. Apply the verified open solidification profiles if thickness is wanted; the UV version needs two separated caller rectangles at the two cuff seams.

```text
open_loft([[(-2,-1,0),(2,-1,0),(2,1,0),(-2,1,0)],[(-1.5,-1,1),(1.5,-1,1),(1.5,1,1),(-1.5,1,1)],[(-1,-1,3),(1,-1,3),(1,1,3),(-1,1,3)]],uv=true) |> solidify_open_uv(-0.1,0.2,charts=[(0,2,3,3,4),(8,4,5,5,6)]) |> check(watertight)
```

Actual Apple ARM64 Wang 1.1.0 `CWANG=0` production `Script.eval_script`: strict ownership 1293 functions/54 modules, zero diagnostics; three selected Source tests passed. A tapered 3-ring sleeve produced 12 vertices/16 triangles/48 UV corners, eight boundary edges, exact sampled ring arclengths and normalized heights; `uv=false` retained the same side topology. The two-cuff pipeline produced a watertight shell of 24 vertices/48 triangles/144 UV corners with positive signed volume and retained front/back source UV rows. Missing/wrong UV flag, opposing correspondence, nonhorizontal/mismatched rings and wrong orientation refused. No full CLI, native/WBC integration, publisher, GUI, renderer, document transfer, global intersection or physical garment validation was performed.

## Optional local area guard for curve deformation

Add `area_guard=(min_ratio,max_ratio)` to the existing `curve_deform` modeling operation to reject a candidate with any triangle area outside the explicitly requested inclusive range relative to its undeformed source. Both ratios must be finite and satisfy 1e-6 ≤ min ≤ max ≤ 1,000,000. With no guard, the existing deformation path and limits are unchanged. The optional profile limits the source and detached candidate to 65,536 vertices/131,072 indexed triangles, finite coordinates and corner UVs within ±1,000,000, valid triangle indices, complete UV extent and nondegenerate triangle cross-product length >1e-12. Vertex/triangle counts, all triangle indices and raw corner UV bit patterns must match. It rejects a candidate with `E_VALUE`, including the failed face where applicable; there is no automatic repair or change to the existing curve kernel. The typed `CurveAreaGuard.audit` also returns the observed minimum and maximum ratios on success.

Area magnitude alone cannot prove orientation, prevent folds or detect global self-intersection, collision or physical fabric fit. For example, a bent sleeve with explicit source rings can use the existing curve transport and an optional `area_guard=(0.2,5)` before its two cuff UV solidification.

Actual Apple ARM64 Wang 1.1.0 `CWANG=0` production `Script.eval_script`: strict ownership 1301 functions/55 modules, zero diagnostics, three selected Source tests passed. A gentle curved sleeve matched the default deformation's exact vertex coordinates, triangle IDs and UV bits, then successfully solidified both cuffs. Extreme transverse scale and invalid ratios refused. Direct helper controls verified an exact 0.25 triangle area ratio from uniform half-scale and rejected changed topology, changed UV, nonfinite coordinates and collapsed geometry. No full CLI, native/WBC integration, GUI, publisher, renderer, or physical validation was performed.

## Explicit panel inset side chart (direct geometry API)

`PanelInset.inset_uv(source,faces,width,depth,segments,individual,u0,v0,u1,v1)` is an opt-in direct geometry profile alongside the unchanged existing `inset` kernel. The caller supplies one finite ordered side-strip rectangle strictly disjoint from the complete source UV bounding box (touching also refuses). Source geometry must have finite coordinates within ±1,000,000, valid indexed nondegenerate triangles, complete finite nondegenerate corner UV faces; mirrored source UV winding remains allowed. Limits are 65,536 vertices, 131,072 triangles, 1–4,096 unique selected faces, 1–32 segments, and conservative 3×selected faces×segments ≤131,072 added band vertices. Existing kernel geometry, material, parent IDs, face order and all original/cap corner UV bits remain unchanged. Only the appended bands are mapped from the existing normalized contour-arclength/segment strip into the rectangle; endpoints are exact and every mapped band triangle must have positive finite UV area. Multiple contours retain the existing shared strip allocation. The result refuses invalid/collapsed geometry or chart atomically without a partial candidate. It does not auto-pack charts, inspect global source-chart overlap, guarantee global mesh intersections or physical fit, or change the existing script/Agent/document/publisher behavior.

Actual Apple ARM64 official Wang 1.1.0 (SHA-256 `c91f029a0c06ccb59a06b695a1cb67923c8db8f04a6536876f4df45727f9c72c`), `CWANG=0`, strict ownership 294 functions/11 modules, zero diagnostics, three selected direct Source tests (3/3). A rectangular two-segment inset had 12 vertices, 18 triangles and 54 UV corners; a true annulus with two contours had 16 vertices, 24 triangles and 72 UV corners. Both matched the original kernel's geometry/indices/material/parent order, preserved original UV bits, and mapped only side bands to the requested rectangle. Invalid segment extent, touching or overlapping chart, zero rectangle extent, missing/nonfinite/degenerate UVs and malformed/degenerate geometry refused with no candidate. Source mesh unchanged. No native/WBC, script/CLI, GUI, renderer, publisher or user assets were exercised.

### Existing script and Agent topology integration of inset side charts

Use the optional named `side_chart=(u0,v0,u1,v1)` in `panel_inset`, or JSON `"side_chart":[u0,v0,u1,v1]` with the existing `mesh.inset_faces` thickness profile. Both use the same tested `PanelInset.inset_uv` kernel. No chart keeps the old operation; Agent factor/distance profiles refuse the new key. The Agent success receipt includes the explicit rectangle. Its existing boundary-parent, skin/lock and sparse morph-remap path remains unchanged; there is no new automatic atlas packing or document-level attribute coverage claim.

Actual Apple ARM64 official Wang 1.1.0 `CWANG=0` (SHA-256 `c91f029a0c06ccb59a06b695a1cb67923c8db8f04a6536876f4df45727f9c72c`): strict ownership 2270 functions/92 modules, zero diagnostics and three selected direct Source integration cases (3/3, separate from the prior direct geometry tests). Real `Script.eval_script` polygon → UV → inset produced 12 vertices, 18 triangles and 54 UV corners, with exact old geometry/cap UVs and only the expected side-chart change. Real in-memory `AgentTopology.edit` on a bound rectangle produced eight new boundary-parent rows with exact old geometry/cap UV, chart receipt, parent weight slots/DQ/locks and retained sparse morph delta via its existing `remap_shapes` path. Malformed chart, missing UV, overlap and legacy factor option refused; original mesh and skin remained unchanged. Script/Agent catalog text was updated statically; full CLI, native/WBC, GUI, renderer, publisher, general document attribute layers and user assets were not exercised.

### Agent topology integration of explicit multi-boundary Solidify charts

The existing `mesh.solidify` operation opts into the same bounded multi-loop UV geometry profile only when the caller includes explicit `charts:[[seam,u0,v0,u1,v1],...]`. Thickness/offset map to lower and upper extents; the existing no-chart shell path remains unchanged. Front face IDs and original front corner UV bits are preserved; backs follow in corresponding source face order, then side stitches. Each new back vertex retains its existing source-parent skin slots, DQ, locks and sparse morph delta through the existing Agent remap. Success includes explicit charts, loop edge counts/perimeters, walls, signed volume and first back/side face IDs. Invalid or missing loop charts refuse before remap, without automatic atlas packing or a complete document-attribute claim.

Actual Apple ARM64 official Wang 1.1.0 `CWANG=0` (SHA-256 `c91f029a0c06ccb59a06b695a1cb67923c8db8f04a6536876f4df45727f9c72c`): strict ownership 2271 functions/92 modules, zero diagnostics, three selected direct `AgentTopology.edit` Source cases (3/3). A real bound annulus used the two explicit loop charts, 0.5 thickness and 0.5 offset: 16 vertices, 32 triangles, 96 corner UVs, watertight, signed volume 6 and loop perimeters 16/8. Actual vertices, remapped triangle indices and every corner matched the typed geometry oracle; old front IDs/UVs, bound skin/DQ/locks and sparse morph deltas were retained. Invalid/missing/overlapping charts and invalid offset refused, while the no-chart route remained available with its old front/order and extents. Agent CLI capability metadata was updated statically only. No full CLI/native/WBC, GUI, renderer, publisher, global collision or physical-fit validation was performed.
