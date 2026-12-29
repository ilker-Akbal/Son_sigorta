"""Check one clean EEA simulator launch. XCTest separately proves the UI choice.

UMP 3.1.0 status 3 means a decision was obtained. It does not say which one.
Never print raw input lines, even on failure.
"""
import argparse
from pathlib import Path


def check(lines):
    session = reset = eea = required = False
    pending = None
    obtained = eligible = denied = False
    started = initialized = banner = impression = False
    active = True

    def require(condition, reason):
        if not condition:
            raise ValueError(f"trace line {number}: {reason}")

    number = 0
    for number, raw in enumerate(lines, 1):
        line = raw.strip()
        if not line:
            continue
        if line in ("app active", "app inactive"):
            active = line == "app active"
        elif line == "session start":
            require(not session, "multiple sessions in clean-launch trace")
            session = True
        elif line == "UMP QA fresh reset":
            require(session and not reset, "expected one fresh reset after session start")
            reset = True
        elif line == "UMP QA geography EEA":
            require(reset, "missing fresh reset")
            eea = True
        elif line == "UMP update request":
            require(pending is None, "overlapping UMP requests")
            eligible = required = False
            pending = "update"
        elif line.startswith("UMP update status="):
            eligible = False
            required = line == "UMP update status=1 form=1"
            if required:
                require(eea, "required form before fresh EEA configuration")
            pending = None
        elif line in ("UMP form request", "UMP options request"):
            require(pending is None, "overlapping UMP requests")
            if line == "UMP form request":
                require(required and not obtained, "unexpected or duplicate required form")
                pending = "form"
            else:
                require(obtained, "options before initial decision")
                pending = "options"
            eligible = False
        elif line.startswith(("UMP form failed", "UMP options failed", "UMP update failed")):
            eligible = False
            pending = None
        elif line.startswith("UMP form closed"):
            require(pending == "form" and line == "UMP form closed status=3",
                    "missing completion of the requested mandatory form")
            pending = None
            obtained = True
            eligible = False
        elif line.startswith("UMP options closed"):
            require(pending == "options", "unexpected options closure")
            pending = None
            eligible = False
        elif line.startswith("UMP canRequestAds="):
            eligible = obtained and pending is None and line == "UMP canRequestAds=1"
        elif line == "ATT request" or line.startswith("ATT settled "):
            denied = line == "ATT settled denied"
        elif (line in ("GMA start", "GMA initialized", "banner ready", "banner impression")
              or line.startswith(("request ", "ready "))):
            require(eligible and denied, "ad activity without resolved UMP eligibility and ATT denial")
            if line == "GMA start" or line.startswith("request "):
                require(active, "ad request while app inactive")
            if line == "GMA start":
                require(not started, "duplicate GMA start")
                started = True
            elif line == "GMA initialized":
                require(started and not initialized, "unexpected GMA initialization callback")
                initialized = True
            else:
                require(initialized, "ad activity before GMA initialization")
                if line == "request banner":
                    banner = True
                elif line in ("banner ready", "banner impression"):
                    require(banner, "banner callback before banner request")
                    if line == "banner impression":
                        impression = True

    require(obtained, "missing clean EEA form completion")
    require(started and initialized, "missing GMA start or initialization callback")
    require(impression, "missing banner impression")
    require(pending is None, "unfinished UMP request")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("language", choices=("tr", "en"))
    args = parser.parse_args()
    try:
        with args.trace.open(encoding="utf-8") as stream:
            check(stream)
    except (OSError, UnicodeError):
        parser.exit(1, "Unreadable simulator trace.\n")
    except ValueError as error:
        parser.exit(1, f"{args.language}: {error}\n")
    print(f"{args.language}: EEA decision obtained, ATT denied, one GMA start and banner impression verified.")


if __name__ == "__main__":
    main()
