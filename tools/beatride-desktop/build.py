"""Package the simulator with the actual BeatRide game classes. No dependencies."""
import argparse
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile, ZIP_DEFLATED
import shutil

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
parser = argparse.ArgumentParser()
parser.add_argument("--output", type=Path, required=True, help="ZIP output path")
args = parser.parse_args()
with TemporaryDirectory() as tmp:
    root = Path(tmp) / "BeatRide Desktop"
    game = root / "game"
    game.mkdir(parents=True)
    (root / "music").mkdir()
    for name in ("project.godot", "Desktop.gd", "Desktop.tscn", "SimulatedRider.gd", "test_desktop.gd"):
        shutil.copy2(HERE / name, game)
    for name in ("BeatChart.gd", "BeatHighway.gd", "BeatLogic.gd", "BeatStageAudio.gd", "BeatFestivalStage.gd", "FantasyFestival.webp"):
        shutil.copy2(REPO / "games/games/beatride" / name, game)
    for name in ("LICENSE", "NOTICE", "THIRD_PARTY_NOTICES.md"):
        shutil.copy2(REPO / name, root)
    shutil.copy2(HERE / "launch.cmd", root)
    shutil.copy2(HERE / "README.md", root)
    shutil.copy2(REPO / "tools/beatride-studio/BeatRideStudio.html", root)
    (root / "music" / "Put-your-music-here.txt").write_text(
        "Copy your own MP3, OGG or WAV tracks here, alongside library.json exported by BeatRide Studio.\n"
        "You may also open an external library through the desktop game's file picker.\n", encoding="utf-8")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(args.output, "w", ZIP_DEFLATED) as archive:
        for file in sorted(root.rglob("*")):
            if file.is_file():
                archive.write(file, file.relative_to(root.parent))
    print(args.output.resolve())
