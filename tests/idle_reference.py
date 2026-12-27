"""Historical V2 replay of the v1 policies. V3 cycle timings use idle_pacing.gd.

Run python tests/idle_reference.py --reference-dir DIR to also compare the supplied
son_sigorta_ekonomi_{verileri,sonuclari}.json files. No need to run external code.
Only this mathematical replay floors a fractional coin at a session boundary.
"""

import argparse
from bisect import bisect_right
from decimal import Decimal, localcontext
from fractions import Fraction
from itertools import accumulate
import json
from math import isqrt
from pathlib import Path
from unittest import TestCase


GAME_DATA = Path(__file__).resolve().parents[1] / "data" / "idle.json"
CORE = [("income",), ("power",), ("income",), ("income",)]
OFFLINE = "offline_three_10min_sessions_daily"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def archived_v2():
    """Project the shared tables onto the old continuous-income model only."""
    data = read(GAME_DATA)
    data["schema_version"] = 1
    data["candidate"] = "2026-12-27-v1"
    data["prestige"] = data.pop("v2_prestige")
    data.pop("v3_prestige")
    data["income_milestones"] = data.pop("v3_income_milestones")
    p = data["parameters"]
    p["prestige_catalogue_budget"] = data["prestige"]["max_lifetime_points"]
    p["max_level"] = p.pop("physical_final_level")
    p["prestige_scale"] = int(data["prestige"]["eligible_earnings_scale"])
    data.pop("production")
    for business in data["buildings"]:
        business.pop("cycle_seconds")
        business.pop("progression_order")
    prices = data["centre"]["ordinary_next_upgrade_prices"]
    for level, value in prices.items():
        assert int(value) == p["centre_base"] * p["centre_growth"] ** int(level)
        prices[level] = str(100 * p["centre_growth"] ** int(level))
    p["centre_base"] = 100
    return data


def check_tables(data):
    """Derive every price independently, including ceilings before adding prices."""
    p = data["parameters"]
    buildings = data["buildings"]
    assert len({b["id"] for b in buildings}) == len(buildings) == 24
    assert len({b["district"] for b in buildings}) == 4
    growth = Fraction(p["upgrade_growth"])
    for i, b in enumerate(buildings):
        assert b["order"] == i + 1
        assert b["fixed_power"] == b["district_number"] == 1 + i // 6
        connection = p["connection_base"] * p["connection_growth"] ** (i - 1) if i else 0
        assert b["connection_price"] == str(connection)
        assert b["base_income_per_second"] == str(2 * p["income_growth"] ** i)
        numerator, denominator = 10 * p["income_growth"] ** i, 1
        prices = b["upgrade_price_by_current_level"]
        assert len(prices) == p["max_level"] - 1
        for level in range(1, p["max_level"]):
            expected = (numerator + denominator - 1) // denominator
            assert prices[str(level)] == str(expected), (b["id"], level, expected)
            numerator *= growth.numerator
            denominator *= growth.denominator
    centre = data["centre"]
    capacity = centre["capacity_base"]
    prices = {}
    while capacity < sum(b["fixed_power"] for b in buildings):
        prices[str(len(prices))] = str(p["centre_base"] * p["centre_growth"] ** len(prices))
        capacity += centre["capacity_per_level"]
    assert prices == centre["ordinary_next_upgrade_prices"]
    prestige = data["prestige"]
    scale = p["prestige_scale"]
    assert str(scale) == prestige["eligible_earnings_scale"]
    assert p["prestige_catalogue_budget"] == prestige["max_lifetime_points"]
    for q in range(prestige["max_lifetime_points"] + 1):
        n = scale ** 4 * 10 ** q
        root = isqrt(isqrt(n))
        assert prestige["thresholds"][str(q)] == str(root + (root ** 4 < n) - scale)


class Run:
    """A mathematical policy replay. All runtime prices and effects use game tables."""

    def __init__(self, data):
        self.buildings = data["buildings"]
        self.centre = data["centre"]
        self.shop = data["prestige"]
        self.max_level = data["parameters"]["max_level"]
        self.cap = data["parameters"]["offline_limit_seconds"]
        self.thresholds = [int(self.shop["thresholds"][str(q)])
                           for q in range(self.shop["max_lifetime_points"] + 1)]
        self.milestones = [m["level"] for m in data["income_milestones"]]
        self.bonuses = [Fraction(1)]
        for milestone in data["income_milestones"]:
            bonus = Fraction(milestone["additional_multiplier_numerator"],
                             milestone["additional_multiplier_denominator"])
            self.bonuses.append(self.bonuses[-1] * bonus)
            assert self.bonuses[-1] == Fraction(milestone["cumulative_multiplier"])
        self.prices, self.prefix, self.rates = [], [], []
        for b in self.buildings:
            prices = [0] + [int(b["upgrade_price_by_current_level"][str(level)])
                            for level in range(1, self.max_level)]
            self.prices.append(prices)
            self.prefix.append(list(accumulate(prices, initial=0)))
            base = int(b["base_income_per_second"])
            self.rates.append([int(base * level * self.bonuses[bisect_right(self.milestones, level)])
                               for level in range(self.max_level + 1)])
        self.time = Decimal(0)
        self.levels = [0] * len(self.buildings)
        self.plans = [0] * len(self.buildings)
        self.claimed = self.unspent = self.cash = self.earned = 0
        self.global_rank = self.power_rank = self.purchases = self.resets = 0
        self.grid = self.centre["start_level"]
        self.unlocked = False
        self.marks, self.events = {}, []

    def capacity(self, level):
        base = self.centre["capacity_base"] + self.centre["capacity_per_level"] * level
        return base * self.centre["power_perk_multiplier"] ** self.power_rank

    def load(self):
        return sum(b["fixed_power"] for b, level in zip(self.buildings, self.levels) if level)

    def revenue(self, i, level):
        income = self.rates[i][level] * self.shop["global_income_multipliers"][self.global_rank]
        return income * self.shop["building_multiplier"] ** self.plans[i]

    def rate(self):
        return sum(self.revenue(i, level) for i, level in enumerate(self.levels) if level)

    def pending(self):
        return max(0, bisect_right(self.thresholds, self.earned) - 1 - self.claimed)

    def missing(self, cost):
        return max(0, self.thresholds[self.claimed + max(0, cost - self.unspent)] - self.earned)

    def snapshot(self):
        return dict(time_s=round(float(self.time), 3), cash=str(self.cash), earned=str(self.earned),
                    income_per_second=str(self.rate()), connections=sum(map(bool, self.levels)),
                    levels=self.levels.copy(), centre_level=self.grid, capacity=self.capacity(self.grid),
                    load=self.load(), lifetime_points=self.claimed, unspent_points=self.unspent,
                    pending_points=self.pending(), global_rank=self.global_rank, power_rank=self.power_rank,
                    building_ranks=self.plans.copy(), resets=self.resets, purchase_actions=self.purchases)

    def produce(self, amount, duration):
        assert amount >= 0 and duration >= 0
        for q in (3, 5, self.shop["max_lifetime_points"]):
            delta = self.thresholds[q] - self.earned
            if 0 < delta <= amount:
                when = self.time + duration * delta / amount
                snap = self.snapshot()
                snap.update(time_s=round(float(when), 3), earned=str(self.earned + delta),
                            cash=str(self.cash + delta), pending_points=q - self.claimed)
                self.marks[f"points_{q}"] = snap
        self.time += duration
        self.earned += amount
        self.cash += amount

    def away(self, now, previous):
        elapsed = max(0, now - previous)
        credited = min(elapsed, self.cap)
        self.produce(self.rate() * credited, Decimal(credited))
        self.time += elapsed - credited
        return max(now, previous)

    def reset(self):
        reward = self.pending()
        if not self.unlocked or not reward:
            return False
        before = self.snapshot()
        self.claimed += reward
        self.unspent += reward
        self.cash = 0
        self.levels = [1] + [0] * (len(self.buildings) - 1)
        self.grid = self.centre["start_level"]
        self.resets += 1
        self.events.append(dict(before=before, reward=reward, after_reset=self.snapshot()))
        return True

    def perk_cost(self, kind):
        if kind == "income":
            return self.shop["global_income_rank_prices"][self.global_rank]
        if kind == "power":
            assert self.power_rank < self.shop["power_perk_max_rank"]
            return self.shop["power_perk_price"]
        assert self.plans[int(kind[1:])] < self.shop["per_building_income_perk_max_rank"]
        return self.shop["per_building_income_perk_price"]

    def buy(self, batch):
        cost = sum(self.perk_cost(plan) for plan in batch)
        assert cost <= self.unspent
        self.unspent -= cost
        for plan in batch:
            if plan == "income":
                self.global_rank += 1
            elif plan == "power":
                self.power_rank += 1
            else:
                self.plans[int(plan[1:])] += 1
        self.events.append(dict(bought=list(batch), after_shop=self.snapshot()))

    def cost(self, i, current, target):
        return self.prefix[i][target] - self.prefix[i][current]

    def choices(self, policy):
        """Compare time to afford plus payback. A new plot includes necessary grid expansions."""
        n = sum(map(bool, self.levels))
        if n < len(self.buildings):
            grid = self.grid
            price = int(self.buildings[n]["connection_price"])
            need = self.load() + self.buildings[n]["fixed_power"]
            while self.capacity(grid) < need:
                price += int(self.centre["ordinary_next_upgrade_prices"][str(grid)])
                grid += 1
            for target in ((1,) if policy == "myopic" else (1, 10, 25, *self.milestones)):
                yield n, target, grid, price + self.cost(n, 1, target), self.revenue(n, target)
        for i, level in enumerate(self.levels):
            if not level or level == self.max_level:
                continue
            next_mark = self.milestones[bisect_right(self.milestones, level)]
            for target in {level + 1, next_mark}:
                gain = self.revenue(i, target) - self.revenue(i, level)
                yield i, target, self.grid, self.cost(i, level, target), gain

    def session(self, end, policy, batches, stop_max=False):
        while self.time < end:
            needed = None
            if batches:
                cost = sum(self.perk_cost(kind) for kind in batches[0])
                if self.unspent >= cost:
                    self.buy(batches.pop(0))
                    continue
                if self.unlocked:
                    needed = self.missing(cost)
                    if not needed:
                        if not self.reset():
                            raise AssertionError("Eligible prestige did not award points")
                        continue
            rate = self.rate()

            def score(action):
                i, _, _, price, gain = action
                wait = Decimal(max(0, price - self.cash)) / max(1, rate)
                return wait + Decimal(price) / gain, price, i

            action = min(self.choices(policy), key=score, default=None)
            if action is None and stop_max:
                break
            if action is not None:
                i, target, grid, price, _ = action
                if policy == "incremental":
                    first = self.levels[i] + 1
                    price -= self.cost(i, first, target)
                    target = first
                deficit = max(0, price - self.cash)
                assert rate or deficit == 0
            if needed and (action is None or needed <= deficit) and self.time + Decimal(needed) / rate <= end:
                self.produce(needed, Decimal(needed) / rate)
                continue
            if action is None or self.time + Decimal(deficit) / max(1, rate) > end:
                self.produce(int((end - self.time) * rate), end - self.time)
                break
            self.produce(deficit, Decimal(deficit) / max(1, rate))
            self.cash -= price
            self.levels[i] = target
            self.grid = grid
            self.purchases += 1
            assert self.cash >= 0 and self.load() <= self.capacity(self.grid)
            count = sum(map(bool, self.levels))
            self.unlocked |= count >= self.shop["unlock_connected_buildings"]
            if count % 6 == 0 and f"building_{count}" not in self.marks:
                self.marks[f"building_{count}"] = self.snapshot()
            if min(self.levels) == self.max_level:
                self.marks["all_buildings_max"] = self.snapshot()

    def replay(self, scenario):
        batches = CORE.copy()
        if scenario == OFFLINE:
            for district in reversed(list(dict.fromkeys(b["district"] for b in self.buildings))):
                batches.append([f"b{i}" for i, b in enumerate(self.buildings) if b["district"] == district])
            for n in range(14 * 3):
                if n:
                    self.away(86400 // 3, 600)
                self.session(self.time + 600, "incremental", batches)
        else:
            self.session(Decimal(168 * 3600), scenario.removeprefix("core_"), batches, stop_max=True)
        assert not batches and min(self.levels) == self.max_level
        return dict(end=self.snapshot(), milestones=self.marks, events=self.events)


def check_invariants(data):
    """Exercise the reference's eleven groups before comparing the long replays."""
    r = Run(data)
    for point, threshold in enumerate(r.thresholds[1:], 1):
        r.earned = threshold - 1
        assert r.pending() == point - 1
        r.earned = threshold
        assert r.pending() == point

    for i, prices in enumerate(r.prices):
        for lo, hi in ((1, 50), (49, 100), (99, 200)):
            assert r.cost(i, lo, hi) == sum(prices[lo:hi])

    r = Run(data)
    assert [r.revenue(0, level) for level in (49, 50, 99, 100, 199, 200)] == [98, 150, 297, 600, 1194, 3600]
    r.levels[0] = 200
    assert r.load() == 1

    r.earned, r.cash = r.thresholds[3], 500
    assert not r.reset()
    r.levels[:6] = [1] * 6
    r.grid, r.unlocked = 2, True
    assert r.reset() and not r.reset()
    r.buy(["income"])
    assert (r.earned, r.claimed, r.unspent, r.pending(), r.rate()) == (r.thresholds[3], 3, 0, 0, 4)

    r = Run(data)
    r.cash = r.thresholds[1]
    assert r.earned == r.pending() == 0

    r.cash = 0
    r.levels[:2] = [1, 1]
    assert r.load() == r.capacity(r.grid)
    r.produce(r.rate() * 10, Decimal(10))
    assert r.cash == r.earned == 80

    r = Run(data)
    r.levels[0] = 1
    cursor = r.away(40_000, 0)
    assert cursor == r.away(40_000, cursor) == r.away(39_900, cursor) == 40_000
    assert r.earned == r.cash == 57_600

    r = Run(data)
    r.levels = [r.max_level] * len(r.buildings)
    r.grid = len(r.centre["ordinary_next_upgrade_prices"])
    assert r.load() == r.capacity(r.grid) == 60
    r.session(Decimal(3600), "incremental", [])
    assert r.cash == r.earned == r.rate() * 3600

    r.earned, r.claimed, r.unspent = 1_200_000_000, 3, 1
    assert r.pending() == 1 and r.missing(5) == 4_323_413_252

    r = Run(data)
    r.levels[0] = 1
    r.cash, r.earned = 10, 20
    r.session(Decimal("0.1"), "incremental", [])
    assert r.levels[0] == 2 and r.cash == 0 and r.earned == 20

    budget = (sum(r.shop["global_income_rank_prices"]) + r.shop["power_perk_price"]
              + len(r.buildings) * r.shop["per_building_income_perk_price"])
    assert budget == r.shop["max_lifetime_points"] == 44
    assert r.thresholds[budget] > 2 ** 63 - 1


def compare_reference(data, folder):
    original = read(folder / "son_sigorta_ekonomi_verileri.json")
    reference = read(folder / "son_sigorta_ekonomi_sonuclari.json")
    # The game adds identifiers and the explicitly documented building-plan multiplier.
    original["note"] = data["note"]
    original["prestige"]["building_multiplier"] = 2
    for source, local in zip(original["buildings"], data["buildings"], strict=True):
        source.update(id=local["id"], district=local["district"])
    TestCase().assertEqual(original, data)
    assert len(reference["checks"]) == 11
    assert reference["parameters"] == data["parameters"]
    assert reference["prestige_thresholds"] == data["prestige"]["thresholds"]
    return reference["scenarios"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference-dir", type=Path, help="Directory containing both original v1 JSONs")
    args = parser.parse_args()
    if not __debug__:
        parser.error("Run without -O so assertions stay enabled")
    data = archived_v2()
    print("Historical V2 comparison only, excluding V3 cycles and plans")
    expected = compare_reference(data, args.reference_dir) if args.reference_dir else None
    check_tables(data)
    check_invariants(data)
    print("PASS: exact tables and 11 invariant groups")
    for scenario in ("core_incremental", "core_bundle", "core_myopic", OFFLINE):
        actual = Run(data).replay(scenario)
        if expected is not None:
            TestCase().assertEqual(expected[scenario], actual, scenario)
        first = actual["events"][0]["before"]["time_s"] / 60
        connected = actual["milestones"]["building_24"]["time_s"] / 3600
        maxed = actual["milestones"]["all_buildings_max"]["time_s"] / 3600
        print(f"{scenario}: first reset {first:.2f} min, 24 connected {connected:.2f} h, "
              f"all at 200 {maxed:.2f} h, resets {actual['end']['resets']}")
    if expected is not None:
        print("PASS: exact match to both supplied JSONs for game tables and four full scenario histories")


if __name__ == "__main__":
    with localcontext() as context:
        context.prec = 90
        main()
