# 制作说明

[回到首页](../README.md) · [本地开发](../LOCAL-DEV.md) · [角色与材质](characters.md)

游玩不需要这里的任何一步。下面的命令都从仓库根目录运行，脚本在 [scripts/_proc](../scripts/_proc) 和 [tools](../tools)。贴图和模型脚本需要 Python 3.12、NumPy、SciPy 和 Pillow。

## 重新生成资源

只在修改了制作源时执行，每条命令会覆盖对应的项目文件。

| 内容 | 怎么做 |
|---|---|
| 地形、海床与开洞 | `python -B scripts/_proc/Coast.py`，需要引擎另行提供的 WorldTerrainCLI。再运行 `python -B scripts/_proc/Habitat.py` 重建种植点、林下遮蔽和银芒远景覆盖图。只再生覆盖图可加 `--cover-only` |
| 土路、草地、岩壁和潮滩贴图 | 改 [Strata.lua](../scripts/_proc/Strata.lua) 或 [Headland.xml](../assets/Materials/Headland.xml) 的 `WTDetail` 首值，运行 `python -B tools/tideforge.py --strata`，写入 [assets/Textures/Strata](../assets/Textures/Strata)。不用重建地形或场景 |
| 断桥与机械兽的金属、釉面 | 改 [Tideforge.lua](../scripts/_proc/Tideforge.lua)，运行 `python -B tools/tideforge.py`，写入 [assets/Textures/Tideforge](../assets/Textures/Tideforge)。机械兽按自身 UV 读取，磨损会随关节运动 |
| 树木和蕉叶贴图 | `python -B tools/tideforge.py --bark` 生成树皮与地衣，`python -B scripts/_proc/Foliage.py` 生成叶片的颜色、法线、透光和粗糙度。改了 [树形](../scripts/_proc/Woodland.lua) 才需要重建场景 |
| 星空、体积云、粒子、展厅影像 | 分别运行 `scripts/_proc/` 里的 `SkyNoise.py`、`Westerly.py`、`Squall.py`、`Transmission.py` |
| 场景与通用模型 | `.\Play.cmd --bake` 运行 [Bake.lua](../scripts/_proc/Bake.lua)，写入 `assets/Scenes/Main.xml`、模型和元数据。随后运行 `python -B tools/lods.py`，给泡泡鱼补上远处用的简化模型 |
| 只重做一件道具 | `.\Play.cmd --refit <名称>`，不动场景。可用的名称见 [Refit.lua](../scripts/_proc/Refit.lua) |
| 红帆、船队与雾钟 | 随场景一起烘焙，形体在 [Packet.lua](../scripts/_proc/Packet.lua)，帆布色纹和风摆在 [Suncloth.shader](../assets/Shaders/BLGL/Suncloth.shader)，行船在 [Homeward.lua](../scripts/Game/Homeward.lua) |
| 反射探针 | 场景稳定后用 `.\Play.cmd --survey-probes` 采集三处 HDR 六面图并预滤波，写入 `assets/Reflections` |
| 着色器清单 | 改过着色器、材质或引擎版本后，运行 `python -B tools/shaders.py`。清单让加载画面提前编译全程用到的着色器，过期也不影响运行 |
| 资源元数据 | `.\Play.cmd --meta`。需要引擎编辑器附带的构建工具，位置见[本地开发](../LOCAL-DEV.md) |

角色模型与贴图以成品随仓库提供。骨架、动作和材质的说明见[角色与材质](characters.md)。

## 首页配图

```bat
python -B tools/gallery.py
```

它会自动玩一遍主线，在固定的时刻截图，再打开标题和检视台各截一张。结果写入 `docs/captures` 和根目录的 `preview.png`，约七分钟。加名字只重拍其中几张，例如 `python -B tools/gallery.py crab home`。取景时刻写在 [Gallery.lua](../scripts/_proc/Gallery.lua)。

## 导演版短片

```bat
.\Play.cmd --record-pv
```

75 秒，13 个机位，60 帧。它用同一个舞台按镜头调度角色，不是连续操作录像。录制、混音、转码和检查一次完成，写入 `docs/pv/`：

- `PV_4K_60fps_Master.mp4`
- `PV_1080p_60fps_Share.mp4`，小于 25 MB，供首页使用
- `PV_Vertical_15s_Highlight.mp4`，9∶16，15 秒

录制前请准备：

- 仓库所在的盘留出 121 GB。4,500 帧原生 3840×2160 无损画面占约 112 GB，成功后自动清理。
- PATH 里有 FFmpeg 9 和 ffprobe。Python 环境另装 psutil。
- 保留启动器窗口，不要最小化游戏。步长固定为 1/60 秒，实际耗时看机器。

所有检查通过后才会替换旧片。旧片缺了某个版本，或被别处改过时，会停下来，不覆盖。

- `.\Play.cmd --check`　只读核对场景、地形和三版短片，提示录制后是否改过场景或制作源。
- `--keep-rushes`　保留原始帧。配合 `python -B tools/cutcheck.py --full --vmaf` 可以逐帧对照。
