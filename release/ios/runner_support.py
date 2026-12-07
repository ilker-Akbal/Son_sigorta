"""Read simulator inventory, isolate generated fixtures and verify native PNGs."""

import argparse
import json
import re
import shutil
import struct
import subprocess
from pathlib import Path

IPHONES = {"iPhone 17 Pro": ("iphone-17-pro", 1206, 2622),
           "iPhone 17 Pro Max": ("iphone-17-pro-max", 1320, 2868)}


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


def boot_simulator(udid):
    # A stuck first boot must not consume the entire acceptance job.
    try:
        subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], check=True, timeout=300)
    except subprocess.TimeoutExpired:
        raise SystemExit(
            f"::error::iPhone simulator boot exceeded 300 seconds (device {udid})."
        ) from None


def save_directory(container):
    container = container.resolve(strict=True)
    slots = [path.resolve() for path in container.rglob("slot-?.save")]
    parents = {path.parent for path in slots if path.name in {"slot-a.save", "slot-b.save"}}
    if len(parents) != 1 or not next(iter(parents)).is_relative_to(container):
        raise SystemExit("Expected one V4 save directory inside the isolated simulator data container.")
    return parents.pop()


def write_fixture(container, fixture):
    destination = save_directory(container)
    source = fixture / "slot-a.save"
    envelope = json.loads(source.read_text(encoding="utf-8"))
    if envelope["version"] != 4 or envelope["sequence"] != 1:
        raise SystemExit("Expected a generated V4 fixture.")
    shutil.copyfile(source, destination / "slot-a.save")
    (destination / "slot-b.save").unlink(missing_ok=True)
    print("Loaded generated fixture into the simulator only:", fixture.name)


def confirm_resume(saved_file, paid_file):
    saved, paid = (next(json.loads(line) for line in path.read_text().splitlines() if line.startswith("{"))
                   for path in (saved_file, paid_file))
    remaining = 6 - saved["bread_progress"]
    ticks = paid["sequence"] - saved["sequence"]
    if not (saved["phase"] == "active" and paid["phase"] == "paid" and 1 <= remaining <= 5
            and paid["settled_bread"] == 6 and paid["last_payment"] == paid["funds"] == 100
            and ticks == remaining and paid["settled_elapsed"] == saved["elapsed"] + remaining):
        raise ValueError(f"Save and finished order do not match: {saved}, {paid}")
    print(f'Resumed {saved["bread_progress"]}/6 after {saved["elapsed"]} seconds. '
          f'Elapsed time reached {paid["settled_elapsed"]} seconds, with {ticks} of {remaining} remaining ticks '
          'committed and exactly 100 paid.')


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
    boot = commands.add_parser("boot")
    boot.add_argument("udid")
    locate = commands.add_parser("save-directory")
    locate.add_argument("container", type=Path)
    fixtures = commands.add_parser("fixture")
    fixtures.add_argument("container", type=Path)
    fixtures.add_argument("fixture", type=Path)
    resume = commands.add_parser("confirm-resume")
    resume.add_argument("saved", type=Path)
    resume.add_argument("paid", type=Path)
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
        case "boot":
            boot_simulator(args.udid)
        case "save-directory":
            print(save_directory(args.container))
        case "fixture":
            write_fixture(args.container, args.fixture)
        case "confirm-resume":
            confirm_resume(args.saved, args.paid)
        case "capture":
            export_captures(args.raw, args.destination, args.encoder, args.width, args.height, args.names)


if __name__ == "__main__":
    main()
