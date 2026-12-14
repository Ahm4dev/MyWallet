from pathlib import Path
import os, shutil, subprocess

# Run with Python 3 from any folder. Flutter 3.24.5 and JDK 17 are required.
os.environ.setdefault("CI", "true")
project = Path(__file__).resolve().parents[1]
flutter = shutil.which("flutter")
if not flutter:
    raise SystemExit("Flutter is missing from PATH. Install Flutter 3.24.5 first.")
for args in (["pub", "get"], ["build", "apk", "--release", "--target-platform", "android-arm64", "--split-debug-info=build/symbols"]):
    subprocess.run([flutter, *args], cwd=project, check=True)
print(project / "build/app/outputs/flutter-apk/app-release.apk")
