# 颐和园 · 雪 — 外部 3D 模型热替换指南 (`AssetCatalog`)

本项目通过 `res://scripts/world/asset_catalog.gd` (`AssetCatalog`) 支持**零代码热替换**外部 `.glb` 3D 资产。
只需将从 **Tripo Studio / 混元 3D (Hunyuan3D) / Sketchfab / Poly Haven / Meshy** 导出或下载的 `.glb` 文件放入下列对应路径，重新打开 Godot 编辑器或直接运行游戏，系统即可自动：

1. **高度归一化与落地对齐**：自动计算模型完整包围盒（AABB），按目标高度等比缩放，并将底面中心严格对齐至 `y = 0.0`。
2. **自动覆雪材质接管**：自动挂载 `res://assets/shaders/snow_accumulate.gdshader`：
   - 若 `.glb` 自带贴图（BaseColor / Normal / Roughness），完整保留原贴图并在朝上的表面叠加世界空间动态积雪与雪晶闪烁；
   - 若 `.glb` 为无贴图白模/雕刻模（如裸石狮模型），自动为其匹配汉白玉/花岗岩 PBR 材质与积雪。
3. **GPU 实例化与自动碰撞**：栏杆石狮、岸边礁石等重复道具自动走 `MultiMeshInstance3D` 单 Draw Call 渲染，同时保留行走碰撞体。

---

## 标准热替换路径清单

| 资产槽位 (`AssetCatalog` key) | 放置路径（相对项目根目录 `D:\godot\颐和园\`） | 建议目标高度 | 朝向约定 | 默认回退 |
| :--- | :--- | :--- | :--- | :--- |
| `stone_lion` | `assets/models/props/stone_lion.glb` | `0.48 m`（石狮本体） | 正面朝 `+Z` | 程序化雕刻汉白玉石狮 |
| `taihu_rock` | `assets/models/props/taihu_rock.glb` | `1.1–1.5 m` | 任意（自动随机旋转） | Poly Haven 扫描太湖/礁石 `.glb` 或程序化太湖石 |
| `rock_garden_01` | `assets/models/props/rock_garden_01.glb` | `1.0–1.4 m` | 任意 | 已内置 Poly Haven CC0 扫描石 (`moon_rock_04`, ~7.6K tris) |
| `rock_boulder_01` | `assets/models/props/rock_boulder_01.glb` | `0.7–1.2 m` | 任意 | 已内置 Poly Haven CC0 扫描石 (`rock_09`, ~12.4K tris) |
| `rock_shore_01` | `assets/models/props/rock_shore_01.glb` | `0.8–1.3 m` | 任意 | 已内置 Poly Haven CC0 扫描石 (`moon_rock_05`, ~9.8K tris) |
| `palace_lantern` | `assets/models/props/palace_lantern.glb` | `0.65 m`（含灯笼与下坠流苏） | 对称 / `+Z` | 程序化六角宫灯 + 动态暖光 |
| `weeping_willow` | `assets/models/foliage/weeping_willow.glb` | `6.8–7.5 m` | 主干倾伏方向朝 `+X`（探向昆明湖） | 程序化枯雪垂柳 + `willow_wind.gdshader` |
| `snow_pine` | `assets/models/foliage/snow_pine.glb` | `6.0–10.0 m` | 垂直向上 `+Y` | `longevity_hill` 覆雪松林 MultiMesh |
| `marble_boat` | `assets/models/landmarks/marble_boat.glb` | `9.5 m`（清晏舫石舫） | 船头朝 `+X` / `+Z` | 预留扩展地标槽位 |
| `winter_walker` | `assets/models/characters/winter_walker.glb` | `1.75 m`（穿冬装游人，带骨骼） | 正面朝 `-Z` / `+Z` | 预留第三人称 / NPC 槽位 |

---

## 导出规范建议（Tripo / Hunyuan3D / Sketchfab / Blender）

1. **格式**：统一导出单文件二进制 **`.glb` (glTF 2.0)**，勾选嵌入贴图（Embed Textures），避免外部贴图路径丢失。
2. **面数预算（面向 RTX 3060 Ti 1080p 60+ FPS）**：
   - 小道具（石狮、宫灯、单块太湖石）：**`3,000 – 18,000` 三角面**，贴图 `1K (1024×1024)`；
   - 树木（垂柳、覆雪古松）：**`15,000 – 45,000` 三角面**，树叶/柳丝使用 Alpha Scissor 贴图；
   - 远景/大型地标（石舫等）：**`30,000 – 80,000` 三角面**，`2K` 贴图以内。
3. **坐标系与法线**：
   - Y 轴向上（glTF 标准），法线朝外，切线空间法线贴图采用 OpenGL (`+Y`) 约定。
   - 若石狮模型导出时连带底座柱身，可通过 `AssetCatalog.instantiate_normalized("stone_lion", 0.56, {"yaw_offset": 0.0})` 自动落地缩放；若仅含石狮本体，默认 `0.48 m` 恰好坐落于汉白玉仰覆莲柱头之上。
4. **刷新导入**：
   - 放入新 `.glb` 后，打开 Godot 编辑器或执行一次命令刷新资源导入缓存：
     ```powershell
     & "D:\godot\Godot_v4.7.2-stable_win64_console.exe" --path "D:\godot\颐和园" --headless --import --quit
     ```
