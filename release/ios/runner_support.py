"""Read simulator inventory, isolate generated fixtures and verify native PNGs."""

import argparse
import json
import os
import re
import shutil
import struct
import subprocess
from pathlib import Path

IPHONES = {"iPhone 17 Pro": ("iphone-17-pro", 1206, 2622),
           "iPhone 17 Pro Max": ("iphone-17-pro-max", 1320, 2868)}


def simulator_inventory():
    result = subprocess.run(["xcrun", "simctl", "list", "--json"], check=True,
                            capture_output=True, text=True, timeout=30)
    return json.loads(result.stdout)


def exact_device(inventory, model, version):
    types = [item for item in inventory.get("devicetypes", [])
             if item.get("name") == model
             and item.get("identifier", "").startswith("com.apple.CoreSimulator.SimDeviceType.")]
    if len(types) != 1:
        raise SystemExit(f"Expected one installed simulator device type for {model}; found {len(types)}.")
    runtimes = [item for item in inventory.get("runtimes", [])
                if item.get("version") == version and item.get("isAvailable") is True
                and item.get("identifier", "").startswith("com.apple.CoreSimulator.SimRuntime.iOS-")]
    # simctl can expose more than one runtime record for the same SDK
    # version. Its devices and create commands address the runtime by ID.
    runtime = "com.apple.CoreSimulator.SimRuntime.iOS-" + version.replace(".", "-")
    identifiers = {item["identifier"] for item in runtimes}
    print(f"iOS {version} available runtime records={len(runtimes)} identifiers={sorted(identifiers)}")
    if runtime not in identifiers:
        raise SystemExit(f"Expected an available iOS {version} simulator runtime with ID {runtime}.")
    device_type = types[0]["identifier"]
    named = [item for item in inventory.get("devices", {}).get(runtime, [])
             if item.get("name") == model and item.get("isAvailable") is True]
    if len(named) > 1 or any(item.get("deviceTypeIdentifier") != device_type for item in named):
        raise SystemExit(f"Ambiguous or mismatched {model} devices on iOS {version}.")
    return device_type, runtime, named[0] if named else None


def ensure_device(label, version):
    models = [model for model, details in IPHONES.items() if details[0] == label]
    if len(models) != 1 or not re.fullmatch(r"[0-9]+\.[0-9]+(?:\.[0-9]+)?", version):
        raise SystemExit("Expected an exact supported iPhone label and iOS runtime version.")
    model = models[0]
    device_type, runtime, existing = exact_device(simulator_inventory(), model, version)
    if existing:
        print(f"Using existing {model} on iOS {version}: {existing['udid']}")
        return
    if os.environ.get("GITHUB_ACTIONS") != "true" or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
        raise SystemExit("Creating the required simulator is limited to a disposable GitHub-hosted Actions runner.")
    result = subprocess.run(["xcrun", "simctl", "create", model, device_type, runtime],
                            check=True, capture_output=True, text=True, timeout=60)
    udid = result.stdout.strip()
    if not re.fullmatch(r"[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}", udid):
        raise SystemExit("simctl create did not return one device UDID.")
    verified_type, verified_runtime, created = exact_device(simulator_inventory(), model, version)
    if (verified_type != device_type or verified_runtime != runtime or created is None
            or created.get("udid") != udid):
        raise SystemExit(f"The created {model} was not available on the exact iOS {version} runtime.")
    print(f"Created {model} on iOS {version}: {udid}")


def choose_devices(inventory_path, sdk):
    inventory = json.loads(inventory_path.read_text(encoding="utf-8"))
    limit = tuple(map(int, sdk.split(".")))
    devices = {}
    for runtime, items in inventory["devices"].items():
        ios = re.search(r"\.iOS-([0-9-]+)$", runtime)
        if not ios:
            continue
        version = tuple(map(int, ios[1].split("-")))
        short_version = version[:len(limit)]
        if sdk == "27.2" and version != limit:
            continue
        if version[0] < 26 or short_version > limit:
            continue
        for item in items:
            model = item["name"]
            if model in IPHONES and item.get("isAvailable") and (model not in devices or version > devices[model][0]):
                devices[model] = (version, item["udid"])
    if "iPhone 17 Pro" not in devices:
        raise SystemExit("No iPhone 17 Pro on an available iOS 26+ runtime supported by the active SDK.")
    for model, (label, width, height) in IPHONES.items():
        if model in devices:
            version, udid = devices[model]
            print(label, model, udid, ".".join(map(str, version)), width, height, sep="\t")


def warm_simulator(udid, log):
    # simctl boot asks CoreSimulator to start the device. Its process can
    # outlive this step; bootstatus below remains the authoritative gate.
    with log.open("wb") as stream:
        subprocess.Popen(["xcrun", "simctl", "boot", udid], stdin=subprocess.DEVNULL,
                         stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
    print("Requested background simulator startup:", udid)


def boot_simulator(udid):
    # A stuck first boot must not consume the entire acceptance job.
    try:
        subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], check=True, timeout=600)
    except subprocess.TimeoutExpired:
        raise SystemExit(
            f"::error::iPhone simulator boot exceeded 600 seconds (device {udid})."
        ) from None


def save_directory(container):
    container = container.resolve(strict=True)
    slots = [path.resolve() for path in container.rglob("idle-v3-2/slot-?.save")]
    parents = {path.parent for path in slots if path.name in {"slot-a.save", "slot-b.save"}}
    if len(parents) != 1 or not next(iter(parents)).is_relative_to(container):
        raise SystemExit("Expected one V3.2 save directory inside the isolated simulator data container.")
    return parents.pop()


def write_fixture(container, fixture):
    destination = save_directory(container)
    sources = [fixture / "idle-v3-2" / ("slot-" + letter + ".save") for letter in "ab"]
    for source in sources:
        envelope = json.loads(source.read_text(encoding="utf-8"))
        if envelope["version"] != 4 or envelope["sequence"] not in (1, 2):
            raise SystemExit("Expected a generated V3.2 fixture in a two-slot envelope.")
    for source in sources:
        shutil.copyfile(source, destination / source.name)
    print("Loaded generated V3.2 fixture into the simulator only:", fixture.name)


def png_info(file):
    with file.open("rb") as image:
        header = image.read(29)
    if len(header) < 29 or header[:16] != b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR":
        raise ValueError(f"Invalid PNG header in {file.name}")
    return struct.unpack(">IIBB", header[16:26])


def export_captures(raw_dir, destination, encoder, width, height, names):
    manifest = json.loads((raw_dir / "manifest.json").read_text(encoding="utf-8"))
    attachments = [attachment for test in manifest for attachment in test.get("attachments", [])]
    destination.mkdir(parents=True, exist_ok=True)
    for name in names:
        matches = [item for item in attachments if re.match(
            rf"^{re.escape(name)}(?:[_.]|$)", item.get("suggestedHumanReadableName", "")
        )]
        if len(matches) != 1:
            raise ValueError(f"Expected exactly one screenshot attachment named {name}")
        image = raw_dir / matches[0]["exportedFileName"]
        if png_info(image)[:2] != (width, height):
            raise ValueError(f"Native screenshot {name} is {png_info(image)[:2]}, expected {(width, height)}")
        output = destination / (name + ".png")
        subprocess.run([encoder, image, output], check=True)
        if png_info(output) != (width, height, 8, 2) or height <= width:
            raise ValueError(f"Unexpected RGB PNG dimensions, depth, or color mode for {name}: {png_info(output)}")
        print(f"{output.name} {width}x{height} portrait RGB")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    devices = commands.add_parser("devices")
    devices.add_argument("inventory", type=Path)
    devices.add_argument("sdk")
    ensure = commands.add_parser("ensure-device")
    ensure.add_argument("label", choices=[details[0] for details in IPHONES.values()])
    ensure.add_argument("version")
    warm = commands.add_parser("warm")
    warm.add_argument("udid")
    warm.add_argument("log", type=Path)
    boot = commands.add_parser("boot")
    boot.add_argument("udid")
    locate = commands.add_parser("save-directory")
    locate.add_argument("container", type=Path)
    fixtures = commands.add_parser("fixture")
    fixtures.add_argument("container", type=Path)
    fixtures.add_argument("fixture", type=Path)
    capture = commands.add_parser("capture")
    capture.add_argument("raw", type=Path)
    capture.add_argument("destination", type=Path)
    capture.add_argument("encoder", type=Path)
    capture.add_argument("width", type=int)
    capture.add_argument("height", type=int)
    capture.add_argument("names", nargs="+")
    args = parser.parse_args()
    match args.command:
        case "devices":
            choose_devices(args.inventory, args.sdk)
        case "ensure-device":
            ensure_device(args.label, args.version)
        case "warm":
            warm_simulator(args.udid, args.log)
        case "boot":
            boot_simulator(args.udid)
        case "save-directory":
            print(save_directory(args.container))
        case "fixture":
            write_fixture(args.container, args.fixture)
        case "capture":
            export_captures(args.raw, args.destination, args.encoder, args.width, args.height, args.names)


if __name__ == "__main__":
    main()
