"""Rebuild the historical V3 table used only when checking old save rights.

The active V3.1 formula and its integer inverse are in sim/idle_curves.gd.
"""

from decimal import Decimal, localcontext, ROUND_CEILING
from pathlib import Path
import json
import sys

CACHE = Path(__file__).resolve().parents[1] / "data/idle_points.json"


def threshold(q):
    with localcontext() as ctx:
        ctx.prec = 120 + len(str(q)) + int(Decimal(q).sqrt())
        exponent = Decimal(q) / 4 if q <= 4 else Decimal(q).sqrt() - 1
        return str(int(((Decimal(10) ** exponent - 1) * 100_000_000).to_integral_value(rounding=ROUND_CEILING)))


if __name__ == "__main__":
    table = [threshold(q) for q in range(513)]
    if "--write" in sys.argv:
        CACHE.write_text(json.dumps(table, indent=2) + "\n", encoding="utf-8")
    assert json.loads(CACHE.read_text(encoding="utf-8")) == table
    print("Exact point cache checked through 512. Extension samples:", {q: threshold(q) for q in [513, 529, 1000, 4097]})
