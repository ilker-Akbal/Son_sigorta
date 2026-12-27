"""Build only our adapter object with the exact headers and flags of Godot 4.7.2."""
import json
from pathlib import Path
import platform
import shlex
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from simulator_engine import GODOT_COMMIT, SCONS_REQUIREMENT


def run(*args, cwd=None):
    return subprocess.check_output(args, cwd=cwd, text=True).strip()


def build(destination, sdk, configuration):
    here = Path(__file__).resolve().parent
    simulator = sdk == "iphonesimulator"
    flags = []
    if configuration == "testflight" and sdk == "iphoneos":
        flags = ["-D", "SON_SIGORTA_TESTFLIGHT"]
    elif configuration == "local-store" and simulator:
        flags = ["-D", "SON_SIGORTA_STOREKIT_TEST"]
    elif configuration != "default":
        raise ValueError("StoreKit configuration does not match the selected SDK")
    arch = platform.machine() if simulator else "arm64"
    target = f"{arch}-apple-ios15.0" + ("-simulator" if simulator else "")
    destination.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="son-storekit-") as scratch:
        work = Path(scratch).resolve()
        engine = work / "engine"
        subprocess.run(["git", "clone", "--quiet", "--depth=1", "--branch=4.7.2-stable",
                        "https://github.com/godotengine/godot.git", engine], check=True)
        if run("git", "-C", engine, "rev-parse", "HEAD") != GODOT_COMMIT:
            raise ValueError("Unexpected Godot revision")
        env = work / "env"
        subprocess.run([sys.executable, "-m", "venv", env], check=True)
        requirements = work / "requirements.txt"
        requirements.write_text(SCONS_REQUIREMENT + "\n")
        subprocess.run([env / "bin/pip", "install", "--require-hashes", "-r", requirements], check=True)
        # core/object/SCsub discovers *.cpp. Building this object alone also generates its headers.
        shutil.copy2(here / "son_store.cpp", engine / "core/object/son_store.cpp")
        scons = [env / "bin/scons", "platform=ios", "target=template_release", "arch=" + arch,
                 "ios_simulator=" + ("yes" if simulator else "no")]
        subprocess.run([*scons, "compiledb=yes", "compiledb_gen_only=yes"], cwd=engine, check=True)
        entries = json.loads((engine / "compile_commands.json").read_text())
        entry, = [e for e in entries if Path(e["file"]).name == "son_store.cpp"]
        args = entry.get("arguments") or shlex.split(entry["command"])
        obj = Path(entry.get("output") or args[args.index("-o") + 1])
        obj = (Path(entry["directory"]) / obj).resolve().relative_to(engine)
        subprocess.run([*scons, str(obj)], cwd=engine, check=True)
        swift = work / "storekit.o"
        subprocess.run(["xcrun", "--sdk", sdk, "swiftc", "-sdk", run("xcrun", "--sdk", sdk, "--show-sdk-path"),
                        "-target", target, "-swift-version", "5", "-D", "SON_IOS_ADS", *flags, "-O", "-parse-as-library",
                        "-emit-object", here / "StoreBridge.swift", "-o", swift], check=True)
        subprocess.run(["xcrun", "libtool", "-static", "-o", destination / "libSonStoreKit.a",
                        engine / obj, swift], check=True)
        shutil.copy2(here / "SonStoreKit.gdip", destination)


if __name__ == "__main__":
    build(Path(sys.argv[1]), sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "default")
