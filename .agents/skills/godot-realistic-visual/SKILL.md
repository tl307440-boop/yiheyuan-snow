---
name: godot-realistic-visual
description: Godot 4 写实视觉开发规范。用于颐和园·雪及类似 3D 写实场景的渲染设置、PBR 材质/Shader、WorldEnvironment、冰面/积雪/石材/植被改造与截图验收。触发词：写实改造、塑料感、白模感、锯齿、冰面 Shader、SSAO/SSIL/SSR、AgX、Godot 写实。
---

# Godot 4 写实视觉开发规范 (Realistic Visual Skill)

## 1. 渲染与采样铁律（彻底消灭像素感）
- 渲染器必须为 `Forward+`（检查 `project.godot`，禁止退回 Compatibility）。
- 全局纹理过滤必须为 `Linear Mipmap Anisotropic`（16x），严禁对非像素素材使用 `Nearest`。
- 禁止用低分辨率 SubViewport 放大拉伸；开启 `MSAA 3D (4x)` + `TAA`，DirectionalShadow 至少 4096。
- 3D 渲染缩放 `rendering/scaling_3d/scale=1.0`。

## 2. 材质与资产铁律
- 严禁仅靠 `albedo_color` 纯色块或代码生成的低清程序化纹理凑数。
- 写实表面（积雪、冰面、青砖、红漆木、琉璃瓦、汉白玉、石狮、山体）必须使用完整 PBR 贴图（Albedo/Normal/Roughness/AO），或 `.gdshader` 多层噪声法线、粗糙度变化、菲涅尔反射。
- 冰面：低粗糙度（0.05~0.2）+ 法线冰裂纹/视差 + SSR 倒影；风吹积雪区高粗糙度 + 微闪烁。
- 积雪：微闪烁（sparkle）+ 柔和阴影过渡；顶部法线积雪叠加。
- 近景石狮/栏杆：世界空间 Triplanar 风化污渍、微法线、粗糙度变化；MultiMesh 实例化风化色差（INSTANCE_CUSTOM）+ 轻微随机扰动。
- 植被：深墨绿针叶 + 顶部积雪着色器，MultiMesh 自然疏密/随机缩放；远山地形加岩石/冬林细节贴图。

## 3. 写实氛围与后期标准 (WorldEnvironment)
- Tonemap 必须 `ACES` 或 `AgX`（本项目用 AgX，`tonemap_mode=4`）。
- 必须配置真实阴雪天 HDRI 或低色温物理天空，配合 `SDFGI` / `VoxelGI`。
- 启用 `SSAO`、`SSIL`、`SSR`（冰面/湖岸倒影），以及低密度冷色调 `Volumetric Fog`。
- 压低环境光、拉高 SSAO 强度，保证雕刻凹槽、栏杆接缝、桥洞有真实暗部。
- 阴雪天预设不要用暖色黄昏 HDRI；雾效要大幅削减近中景密度。

## 4. 视觉验收闭环
- 每次修改场景或 Shader 后，必须运行真实 Forward+ 窗口并截取至少 2 个机位截图。
- 本项目快速截图脚本：`scripts/verify/realism_capture.gd`（bridge_ref / lion_close / lake_hill 三个机位）。
- 将截图与参考照片逐项对比（构图、材质质感、光照对比、锯齿/颗粒感），写具体缺陷清单并继续修复，直到无明显塑料感/像素感。

## 5. 本项目关键落点
- 渲染设置：`project.godot`（rendering 段）
- 环境/预设：`scripts/atmosphere/atmosphere_controller.gd`（运行时覆盖 tscn，必须改这里）+ `scenes/world/atmosphere_rig.tscn`
- 石材 Shader：`assets/shaders/marble_stone.gdshader`，接入 `scripts/world/asset_catalog.gd` 与 `scripts/world/lakeside_builder.gd`
- 冰面：`assets/shaders/frozen_lake.gdshader` + `scenes/world/kunming_lake.tscn`
- 山体/松树：`scripts/world/longevity_hill.gd`（`_build_pine_forest`、`_make_hill_pine_mesh`、`_init_materials`）
- 桥与石狮：`scripts/world/bridge_approach.gd`、`scripts/world/lakeside_promenade.gd`

## 6. MCP 工具
- godot-agent-kit（已安装 `addons/agent_bridge`，Codex MCP server 名 `godot`）：可驱动 Godot 编辑器/运行游戏/截图/执行 GDScript/拉取 Poly Haven 资产。
- 无 MCP 时的兜底：Godot CLI + `scripts/verify/realism_capture.gd`。
