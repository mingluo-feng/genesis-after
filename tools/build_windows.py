"""在隔离工程内导出 Windows 目录版，并压缩为带顶层文件夹的 ZIP。"""
import argparse
import configparser
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
TITLE = "创世纪-以后"
ARCHIVE = f"{TITLE}-Windows-x64.zip"
DEFAULT_OUTPUT = ROOT.parent / "genesis-after-build"


def build(engine, output):
    if output.is_relative_to(ROOT):
        raise SystemExit("成品请放在开发工程之外，用 --output 指定其他目录。")
    output.mkdir(parents=True, exist_ok=True)
    if (output / TITLE).exists() or (output / ARCHIVE).exists():
        raise SystemExit(f"{output} 已有游戏或压缩包，请用 --output 指定空目录，避免覆盖个人扩展。")
    with TemporaryDirectory() as tmp:
        project = Path(tmp) / "project"
        game = Path(tmp) / TITLE
        project.mkdir()
        game.mkdir()
        for pattern in ("project.godot", "world.tscn", "export_presets.cfg", "icon.svg"):
            for path in ROOT.glob(pattern):
                shutil.copy2(path, project)
        # 只收集正式运行目录。试验场和测试不参与导出。
        for folder in ("game", "simulation", "map", "text_core"):
            shutil.copytree(ROOT / folder, project / folder)
        preset = configparser.ConfigParser()
        preset.read(project / "export_presets.cfg", encoding="utf-8")
        for pattern in preset["preset.0"]["include_filter"].strip('"').split(","):
            files = [path for path in ROOT.glob(pattern.strip()) if path.is_file()]
            if not files:
                raise FileNotFoundError(f"导出资源未匹配任何文件：{pattern}")
            for path in files:
                target = project / path.relative_to(ROOT)
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(path, target)
        exe = game / (TITLE + ".exe")
        command = [engine, "--headless", "--path", str(project)]
        subprocess.run([*command, "--import"], check=True)
        subprocess.run([*command, "--export-release", "Windows Desktop", str(exe)], check=True)
        if not exe.is_file() or not exe.with_suffix(".pck").is_file():
            raise RuntimeError("未导出独立的 EXE 和 PCK，请检查 Godot 导出模板。")

        for path in (ROOT / "data").rglob("*"):
            if path.suffix.lower() in {".json", ".md", ".svg", ".jpg", ".png", ".webp"} and path.is_file():
                target = game / path.relative_to(ROOT)
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(path, target)
        (game / "assets").mkdir()
        for name in ("world-river.png", "world-mist.png", "originium-storm.png", "icon-pop.svg", "icon-action.svg",
                     "icon-tech.svg", "icon-rule.svg", "icon-culture.svg"):
            shutil.copy2(ROOT / "assets" / name, game / "assets")
        (game / "mods/data/voices").mkdir(parents=True)
        (game / "mods/assets").mkdir()
        shutil.copy2(ROOT / "tools/Windows-README.txt", game / "README.txt")

        for name in ("LICENSE", "THIRD_PARTY_NOTICES.md", "GODOT_COPYRIGHT.txt"):
            shutil.copy2(ROOT / name, game / name)
        shutil.copy2(ROOT / "docs/使用说明.html", game / "使用说明.html")
        (game / "guide").mkdir()
        for image in ("worlds", "year", "workshop", "country", "library", "map"):
            shutil.copy2(ROOT / "docs/guide" / (image + ".png"), game / "guide")

        archive = Path(tmp) / ARCHIVE
        with ZipFile(archive, "w", compression=ZIP_DEFLATED) as z:
            for path in sorted(game.rglob("*")):
                z.write(path, path.relative_to(tmp).as_posix())
        with ZipFile(archive) as z:
            bad = z.testzip()
            if bad:
                raise RuntimeError("ZIP 校验失败 " + bad)
        # 重新创建文件，使成品继承输出目录的权限，避免沿用临时目录的私有权限。
        shutil.copytree(game, output / TITLE)
        shutil.copyfile(archive, output / ARCHIVE)
    print(output / ARCHIVE, hashlib.sha256((output / ARCHIVE).read_bytes()).hexdigest())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.getenv("GODOT_BIN") or shutil.which("godot"))
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT,
                        help=f"成品目录，默认为 {DEFAULT_OUTPUT}")
    args = parser.parse_args()
    if not args.godot:
        parser.error("请设置 GODOT_BIN、指定 --godot 或将 godot 加入 PATH")
    build(args.godot, args.output.resolve())
