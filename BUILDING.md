# 创世纪-以后 · 源码

[游戏首页](README.md) · [图文使用说明](docs/使用说明.md) · [下载 Windows 发行包](https://github.com/mingluo-feng/genesis-after/releases/latest)

## 运行游戏

使用 Godot 4.8 标准版导入本目录下的 `project.godot`，按 F5。命令行可将 godot 加入 PATH，在仓库根目录运行 `godot --path .`。Windows 也可以把环境变量 `GODOT_BIN` 设为 Godot 可执行文件的完整路径，然后双击 `Play.cmd`。

| 入口 | 用途 |
| --- | --- |
| [Play.cmd](Play.cmd) | 进入游戏，选择世界或打开创始工坊 |
| [ReadHistory.cmd](ReadHistory.cmd) | 试读演示国史 |
| [MapLab.cmd](MapLab.cmd) | 打开地图试验场 |
| [文风研究台.cmd](文风研究台.cmd) | 用同一份实录比较不同文风 |

## 工程目录

- `game` 包含游戏界面、工坊、世界设置和历史管理。
- `simulation` 负责年度结算和地区、居民、国家、资源与演化规则。
- `map` 负责地图生成和显示，`text_core` 负责文本处理。
- `data` 与 `assets` 提供随附世界、国家、配置和图像。
- `labs` 是独立试验工具，`tests` 是回归用例。两者均不随 Windows 游戏分发。

## 打包 Windows 64 位版

安装 Python 3.10 或更高版本，以及与 Godot 4.8 匹配的导出模板。在本目录的 PowerShell 中运行以下命令。输出目录应为空，且位于工程之外。

```powershell
python tools/build_windows.py --output ../genesis-after-build
```

构建会生成游戏目录和 `创世纪-以后-Windows-x64.zip`。发布前完整解压，检查游戏、随附世界和离线说明均可打开。

## 运行测试

在仓库根目录运行以下命令。测试脚本会给每个用例分配独立的临时用户目录。请使用 Godot 4.8 标准版，在 Windows 上推荐将 GODOT_BIN 指向控制台版。

```sh
python tools/test.py
python tools/test.py smoke economy history
python tools/test.py --window world_browser work_flow work_map
```

不指定用例时只跑基础模拟。界面测试需要图形环境。运行失败时，请检查控制台输出的首条脚本错误。
