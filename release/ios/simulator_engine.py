"""Ensure the exported Godot libraries match the selected iOS simulator architecture."""

from pathlib import Path
import platform
import plistlib
import shutil
import subprocess
import sys
import tempfile


GODOT_COMMIT = "ed1daf0bf001b61586d9930840f2f1394092c079"
SCONS_REQUIREMENT = (
    "SCons==4.10.1 --hash=sha256:"
    "bd9d1c52f908d874eba92a8c0c0a8dcf2ed9f3b88ab956d0fce1da479c4e7126"
)
LIBRARIES = {
    "libgodot.a": "libgodot.ios.template_release.arm64.simulator.a",
    "libgodot_camera.a": "libgodot_camera.ios.template_release.arm64.simulator.a",
}


def architectures(path):
    return set(subprocess.check_output(["xcrun", "lipo", "-archs", path], text=True).split())


def simulator_swift_flags(work):
    # Godot #124919: Swift 6.4 crashes at SwiftUIApp.body before the game starts.
    # Only SCons for the source-built arm64 simulator engine needs this frontend.
    # Clang, SDK, Xcode, XCTest and the shipped device template stay unchanged.
    sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"],
                                  text=True).strip()
    if sdk.split(".")[0] != "27":
        return []
    package = work / "swift.pkg"
    release = "swift-6.3.3-RELEASE"
    url = f"https://download.swift.org/{release.lower()}/xcode/{release}/{release}-osx.pkg"
    subprocess.run(["curl", "--proto", "=https", "-fsSL", "--retry", "3", "--max-time", "360",
                    "-o", package, url], check=True)
    signature = subprocess.check_output(["pkgutil", "--check-signature", package], text=True)
    if "1. Developer ID Installer: Swift Open Source (V9AUD2URP3)" not in signature:
        raise RuntimeError("Unexpected Swift toolchain installer identity")
    expanded = work / "toolchain"
    subprocess.run(["pkgutil", "--expand-full", package, expanded], check=True)
    package.unlink()
    frontend, = expanded.glob("**/usr/bin/swift-frontend")
    version = subprocess.check_output([frontend, "-version"], text=True, stderr=subprocess.STDOUT)
    if "Swift version 6.3.3 " not in version:
        raise RuntimeError("Unexpected simulator Swift frontend version")
    print("Godot arm64 simulator frontend:", version.splitlines()[0], flush=True)
    return [f"SWIFT_FRONTEND={frontend}"]


def build_arm64(cache):
    if all((cache / name).is_file() for name in LIBRARIES.values()):
        return
    with tempfile.TemporaryDirectory(prefix="sons-godot-") as directory:
        work = Path(directory)
        source = work / "godot"
        subprocess.run(
            ["git", "clone", "--quiet", "--depth", "1", "--branch", "4.7.2-stable",
             "https://github.com/godotengine/godot.git", source], check=True,
        )
        commit = subprocess.check_output(["git", "-C", source, "rev-parse", "HEAD"], text=True).strip()
        if commit != GODOT_COMMIT:
            raise RuntimeError(f"Unexpected Godot source revision {commit}")
        env = work / "scons-env"
        subprocess.run([sys.executable, "-m", "venv", env], check=True)
        requirements = work / "requirements.txt"
        requirements.write_text(SCONS_REQUIREMENT + "\n", encoding="ascii")
        subprocess.run([env / "bin/pip", "install", "--require-hashes", "--only-binary=:all:",
                        "-r", requirements], check=True)
        jobs = subprocess.check_output(["sysctl", "-n", "hw.logicalcpu"], text=True).strip()
        subprocess.run([env / "bin/scons", f"-j{jobs}", "platform=ios", "target=template_release",
                        "arch=arm64", "ios_simulator=yes", *simulator_swift_flags(work)],
                       cwd=source, check=True)
        cache.mkdir(parents=True, exist_ok=True)
        for name in LIBRARIES.values():
            archive = source / "bin" / name
            if architectures(archive) != {"arm64"}:
                raise RuntimeError(f"Unexpected simulator architecture in {archive.name}")
        for name in LIBRARIES.values():
            shutil.copy2(source / "bin" / name, cache / name)


def prepare(project, cache):
    host = platform.machine()
    found_engine = False
    for framework in sorted(project.glob("*.xcframework")):
        with (framework / "Info.plist").open("rb") as stream:
            entries = plistlib.load(stream)["AvailableLibraries"]
        for entry in entries:
            name = entry["LibraryPath"]
            if (name not in LIBRARIES or entry["SupportedPlatform"] != "ios"
                    or entry.get("SupportedPlatformVariant") != "simulator"):
                continue
            target = framework / entry["LibraryIdentifier"] / name
            actual = architectures(target)
            if host not in actual and host == "arm64":
                build_arm64(cache)
                native = cache / LIBRARIES[name]
                if architectures(native) != {"arm64"}:
                    raise RuntimeError(f"Invalid cached simulator library {native.name}")
                merged = target.with_suffix(".merged.a")
                subprocess.run(["xcrun", "lipo", "-create", target, native, "-output", merged], check=True)
                merged.replace(target)
                actual = architectures(target)
            if host not in actual or (host == "arm64" and actual != set(entry["SupportedArchitectures"])):
                raise RuntimeError(f"Cannot link {name} for {host}, available {sorted(actual)}")
            print(f"{framework.name}/{name}: {', '.join(sorted(actual))}", flush=True)
            found_engine |= name == "libgodot.a"
    if not found_engine:
        raise RuntimeError("Missing exported Godot simulator engine XCFramework")


if __name__ == "__main__":
    prepare(Path(sys.argv[1]), Path(sys.argv[2]))
