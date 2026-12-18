# 天正 T20 V10.0 + AutoCAD 2022 兼容路径实测报告

日期：2026-12-18  
目标：在真实运行的天正环境中验证社区反馈对应的墙宽、门窗宽度回写、轴网、车位四条路径，修复由实机暴露的兼容问题，并明确尚未验证的边界。

## 1. 环境与方法

- 真实桌面程序：**T20天正建筑软件 V10.0 For Autodesk AutoCAD 2022**。AutoCAD 可执行文件版本 R24.1.51；VLA 版本字符串 `24.1s (LMS Tech)`；天正模块已加载，空白新图模型空间为 0。
- 本机不是贡献者环境：反馈原环境是 **T30-Arch V1.0 Build241231 + AutoCAD 2024**；历史基线是 V2.0 Build250811 + AutoCAD 2022。这两套均未在本机复测。
- 执行方式：测试脚本直接调用仓库 Python 函数，经 `acad_conn._com` / pywin32 动态 COM 或现有命令传输进入真实进程；车位和轴网标注走真实命令行。**没有经过 MCP 协议层端到端，也没有验证保存后重开。**
- 每个场景使用独立的可丢弃临时图，不打开或修改用户的正式图纸；不创建提交。原始探针与临时依赖在交付前清理，保留以下数值、轴网回读 JSON 和截图。

## 2. 结果总览

| 路径 | 实测结果 | 结论与边界 |
|---|---|---|
| 直墙宽度 `get_wall_width` / `set_wall_width` | 120/120/240 → 写入 220 → 110/110/220；几何包围盒 Y ±120 → ±110；一次 `_.U` 恢复 120/120/240 与 ±120 | 真实验证普通居中直墙属性读写、回读、几何更新、成功撤销；失败自动回滚/弧墙/偏心墙未实测 |
| 复制门窗 `clone_from_template` / `refresh_opening_width` | 原生门 173 的墙 `HoleArea=2.35`；自动刷新副本 174 → `4.70`；裸 Copy 的 175 保持 `4.70`，显式刷新后 → `7.06` | 真实验证 Width 同值 PUT 可刷新宿主开洞；常规 `verified` 仍只核对 Width；窗/异形/全流程未实测 |
| 自定义轴网 `create_custom_axis_grid` | 8 条 DOTE LINE 成功；原生 `TAxisDim2p` 两方向失败；默认普通 AutoCAD 兼容标注回退成功，逐项回读 | `ok=true` 为兼容标注完成；`native_ok=false`，原生标注对象 0，不能当作天正轴号或尺寸 |
| 车位 `create_parking_spaces` / `number_parking_spaces` | 12 车位线 + 12 块（0→24）；探测并执行 `TParkingNumber`，新增 12 个 `TDbText`（24→36） | 真实成功新建/编号；只核对类型、数量、图层、句柄，未读取编号字符串或验证 `_C` |

## 3. 各路径实测记录

### 3.1 普通直墙宽度

在临时图用真实 `TGWALL` 创建直墙，句柄 `FC`，类型 `TDbWall`，图层 `WALL`。

1. 运行时按名称解析 `LeftWidth` / `RightWidth` / `TotalWidth`，DISPID 分别为 2、3、31。首次读取报 `找不到成员`；检查发现 raw COM 调用把属性 GET 标志写成 1（METHOD）。改为 `DISPATCH_PROPERTYGET=2` 后，值正确为 `120 / 120 / 240`，高度 3000，模型空间一个墙体，Y 范围 ±120。
2. `set_wall_width('FC', 220)` 返回 `ok=true, verified=true, changed=true`。逐次 PUT 后读取：`LeftWidth=110`、`RightWidth=110`，Regen 后 `TotalWidth=220`。查询仍是同一 `TDbWall`、模型空间仅一个实体，Y 范围缩为 ±110。
3. 通过 AutoCAD 命令一次 `_.U`，再调用 `get_wall_width` 和查询：恢复 `120/120/240`，Y 范围恢复 ±120，实体仍一个。
4. 早期进程内 AutoLISP 探针（句柄 `2CE`）还观察到两次 PUT 之间的中间状态：`120/120/240 → 100/120/220 → 100/100/200`；Regen 稳定，一次撤销恢复。这是独立补充证据，脚本见仓库 `repro/t20_wall_width_probe.lsp`。

未覆盖：异常/超时导致的中途失败和自动回滚、任意偏心或弧墙、`TWallThick_C` 批量命令、保存重开。

### 3.2 原生门副本的宽度与宿主墙开洞

用真实 `MC` 流程在临时直墙创建原生门，源句柄 `173`、类型 `TDbOpening`、图层 `WINDOW`、宽 1120、高 2100。独立读取宿主墙 `FC` 的 `HoleArea=2.35`。

1. 调用仓库 `clone_from_template('173', ...)` 创建副本 `174`。返回的 `opening_refresh` 为 `verified=1, failed=0, unavailable=0`，回读副本 Width 1120；独立读取宿主墙 `HoleArea=4.70`。
2. 为验证同值回写本身的作用，测试探针另用裸 `Copy` 创建门 `175`。它仍是宽 1120 的门，但宿主墙 `HoleArea` 保持 `4.70`，说明单靠复制并未刷新宿主洞面积。
3. 调用 `refresh_opening_width('175')`，返回 `ok=true, verified=true, mutated=true`，副本宽度仍回读 1120；独立读取宿主墙 `HoleArea=7.06`，增加 2.36 m²，与门洞 1.12×2.10=2.352 m² 相符。

未覆盖：窗、异形门窗、偏心/弧墙、`build_plan` 全流程、删除副本恢复、失败回滚、保存重开。自动工具的常规返回值不包含独立洞面积核对。

### 3.3 自定义间距轴网与兼容标注回退

调用 `create_custom_axis_grid(origin=(0,0), x_spacings=[6000,6000,6000], y_spacings=[5000,5000,5000], annotate=True)`。

1. 原始 COM 创建 8 条 `DOTE` 层 LINE，逐条图层回读通过，DOTE 图层 LINE 计数 0→8。实机对象名是 `AcDbLine`，原先计数只认 `LINE` 的缺陷已修复。
2. 原生标注两方向均失败。AutoCAD 历史显示真实流程：`TAxisDim2p` → `请选择起始轴线<退出>: 0,7500` → `请选择终止轴线<退出>: 24000,7500` → `选择无效, 重新选择!`；水平方向同样被拒。结果 `native_ok=false`、`annotation_native_ok_count=0`，没有产生 `TDbAxisLabelSet` / `TDbDimension2`。
3. 首版流程随后读取诊断用 `doc.Name` 时遇 COM “被呼叫方拒绝接收呼叫”，误把已完成轴网报为失败；现安全降级为空名称，不回滚或丢弃已创建对象，并加入离线回归。
4. 默认 `plain_fallback=True` 对失败方向绘制普通 AutoCAD 实体，全部在独立层 `T20-AXIS-COMPAT`：
   - 纵向（竖向轴线编号）：TEXT 7、CIRCLE 4、LINE 4；文本实际回读为 `1,2,3,4,6000,6000,6000`。
   - 横向（水平轴线字母）：TEXT 7、CIRCLE 4、LINE 4；文本实际回读为 `A,B,C,D,5000,5000,5000`。
   - 两方向均 `ok=true, verified=true`，每项核对图层/对象类型，TEXT 另核对 `TextString`。总计普通标注 TEXT 14、CIRCLE 8、LINE 8；原 DOTE 线仍为 8 条。整体 `ok=true`、`annotation_fallback_ok_count=2`。

![T20 实测：8 条 DOTE 轴线及普通 AutoCAD 兼容标注](evidence/t20-axis-compat.png)

完整逐项回读见 [t20-axis-compat-result.json](evidence/t20-axis-compat-result.json)。

**语义边界：** 回退只提供可读的轴号、间距文字、引线和圈号，是普通 AutoCAD 兼容图形，不是天正原生标注对象，也不是原生轴号语义。`plain_fallback=False` 可关闭回退。独立 `annotate_axis_span` / `annotate_single_axis` 仍是原生路径，未在 T20 成功验证；其他构建、比例/样式、大图和保存重开未验证。

### 3.4 车位布置与编号

在可丢弃的新图调用最终代码：

1. `create_parking_spaces([0,0], [30000,0])` 返回 `ok=true`，模型空间 0→24，新增 `POLYLINE × 12` 与 `BLOCKREFERENCE × 12`，耗时 2.02 s。
2. `_.ZOOM _E` 后调用 `number_parking_spaces([-100,-100], [29000,5400], [15000,-1000])`，返回 `ok=true, success=true`。命令探测实际使用 `TParkingNumber`；T20 注册表未找到 `TParkingNumber_C`。新增 `TDBTEXT × 12`，模型空间 24→36，耗时 2.48 s。
3. 独立查询到 12 个 `TDbText` 位于 `PKNG-SIGN` 层，句柄 `132`–`13D`。**没有读取实际文字字符串，因此不断言编号 A001 起或逐项正确。**
4. 先前同一路径曾出现首轮 `PostCommand` 静默未执行。`resolve_command` 以唯一标记执行 `getcname` 探测，主线程确认 COM 可接受调用，显式启用的重试在需要时以新一轮 COM 调用恢复；最终代码在新图成功。默认其他命令不重试，不能保证任意 AutoCAD 忙状态。

未覆盖：`_C` 变体、其他规格/尺寸、编号字符串/起始序号、不同选区、保存重开、打印。

## 4. 实机发现并修复的兼容问题

| 问题 | 实机表现 | 修复 |
|---|---|---|
| COM 属性 GET 标志错 | DISPID 有效仍报找不到成员 | raw COM GET 用 2，PUT 用 4；假件同步为真实标志 |
| DOTE 对象名 | 新增 LINE 后增量误报 0 | 通过 `normalize_type` 识别实际 `AcDbLine` |
| 诊断读取影响结果 | 标注后读 `doc.Name` 被 COM 拒绝，已完成结果被判失败 | 安全读取名称；保留真实图层/实体验证 |
| 轴网原生标注不可用 | T20 对自建 DOTE 线报选择无效 | 默认仅对失败方向回退普通 AutoCAD 标注；显式报告非原生 |
| 命令名版本差异 | T20 没有 `TParkingNumber_C` | 运行时探测 `TParkingNumber` 优先，保留 `_C` 候选 |
| 静默未执行的 PostCommand | 无实体增量、提示未变 | 唯一标记探测恢复；停车编号有限三轮、轮间新 COM 调用；默认行为不变 |

## 5. 回归与证据

- 聚焦离线回归：`python/tests/test_t30_feedback.py`，**50 passed, 9 subtests passed**。
- 全量离线回归：`python/tests`，**225 passed, 89 subtests passed**。
- 测试使用假 COM/命令端口，不替代真实 CAD；以上实机测量与离线测试分开陈述。
- 保留证据：[实测截图](evidence/t20-axis-compat.png)、[轴网完整结果 JSON](evidence/t20-axis-compat-result.json)、仓库测试 `python/tests/test_t30_feedback.py`。墙、门窗和车位的数值来自当次真实工具返回及只读查询；其临时图和日志按清理约定不随仓库交付。
