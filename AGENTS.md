# AGENTS.md — 颐和园 · 雪 (Godot 4.7.2, Forward+)

项目根目录：`D:\godot\颐和园`（主场景 `res://scenes/main.tscn`）。

## 渲染与采样铁律（写实模式）
- 渲染器必须为 `Forward+`（`project.godot` 的 `rendering/renderer/rendering_method="forward_plus"`，禁止退回 Compatibility / Mobile）。
- 3D 渲染缩放必须为 `1.0`；抗锯齿必须 `MSAA 4x` + `TAA`，各向异性过滤 `16x`；非像素素材严禁 `Nearest`。
- 禁止低分辨率 SubViewport 放大；方向光阴影分辨率至少 4096，软阴影质量拉高。
- 环境：Tonemap 必须 `AgX`（`tonemap_mode=4`）；`SSAO`、`SSIL`、`SSR` 开启；`SDFGI` 或 `VoxelGI` 至少开启一个；冷色调、低密度体积雾。
- 注意：`scripts/atmosphere/atmosphere_controller.gd` 会在运行时覆盖 `WorldEnvironment` 参数，改 `scenes/world/atmosphere_rig.tscn` 时必须同步改 `_ensure_environment_setup()` 与 `_presets`。

## 材质与资产铁律
- 严禁只靠 `albedo_color` 纯色块或低清程序化纹理凑数。写实表面（积雪、冰面、青砖、红漆木、琉璃瓦、汉白玉、石狮、山体）必须有完整 PBR 贴图或包含多层噪声法线/粗糙度变化/菲涅尔反射的 `.gdshader`。
- 冰面：低粗糙度（0.05–0.2）+ 裂纹法线/视差 + SSR 倒影 + 风吹积雪高粗糙度与微闪烁。
- 积雪：表面微闪烁 + 柔和阴影过渡；顶部法线积雪叠加。
- 近景石狮/栏杆：世界空间 Triplanar 风化污渍、石材微法线、粗糙度变化、顶部积雪；MultiMesh 实例要有风化色差与轻微随机扰动。

## 资产来源
- CC0 PBR/HDRI 可从 Poly Haven 获取（`https://api.polyhaven.com/files/<asset>`），新贴图放 `assets/textures/pbr/<name>/`，HDRI 放 `assets/hdri/`。

## 视觉验收闭环
- 每次改场景/Shader 后必须运行真实 Forward+ 窗口并截图至少 2 个机位，使用：
  `D:\godot\Godot_v4.7.2-stable_win64_console.exe --path "D:\godot\颐和园" --windowed --resolution 1600x900 --script res://scripts/verify/realism_capture.gd -- --out-dir="D:/godot/颐和园/screenshots/realism" --tag=<tag> --preset=0`
- 截图与参考照片（`docs/refs/` 及用户提供的真实颐和园雪景）逐项对比：构图、材质质感、光照对比、锯齿/颗粒感；写出具体缺陷清单并继续修复。
- 已有 MCP：godot-agent-kit（`godot` stdio server，`addons/agent_bridge` 已安装；编辑器内监听 127.0.0.1:6550，游戏内 6551）。详细技能见 `godot-realistic-visual` 与 `godot-gamedev`。
