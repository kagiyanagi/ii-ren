#!/usr/bin/env python3
"""Assert the element data is whole and the periodic table's colour scales are the validated ones.

People revise from this page, and a wrong number shows in no screenshot. Checked: 118 elements,
all placed and in a coloured family, with spot values pinned; the palettes unedited since they
were validated for colour-blind separation; and the page's own ramp code, run with node.

Run: python3 tools/check-periodic-table.py [the elements/ folder; overlay's by default]
"""
import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else (
    pathlib.Path(__file__).parent.parent
    / "overlay/dots/.config/quickshell/ii/modules/ii/cheatsheet/elements")
data_js = (ROOT / "periodic_table.js").read_text()
theme_js = (ROOT / "elements_theme.js").read_text()

fail = []


def check(ok, msg):
    if not ok:
        fail.append(msg)


# --- 1. the data ------------------------------------------------------------

body = data_js.split("const elements = [", 1)[1].split("\n];", 1)[0]
elements = json.loads("[" + body + "]")
by_symbol = {e["symbol"]: e for e in elements}

check(len(elements) == 118, f"{len(elements)} elements, not 118")
check([e["number"] for e in elements] == list(range(1, 119)),
      "atomic numbers are not 1..118 in order")
check(len({e["symbol"] for e in elements}) == 118, "two elements share a symbol")

for e in elements:
    check(1 <= e["x"] <= 18, f"{e['symbol']} sits at column {e['x']}, outside the 18-wide grid")
    check(1 <= e["y"] <= 10, f"{e['symbol']} sits on row {e['y']}, outside the table")
    check(e["block"] in ("s", "p", "d", "f"), f"{e['symbol']} is in block {e['block']!r}")
    check(bool(e["config"]) and bool(e["configShort"]),
          f"{e['symbol']} has no electron configuration")
    check(bool(e["shells"]), f"{e['symbol']} has no shell occupancies")
    check(sum(e["shells"]) == e["number"],
          f"{e['symbol']}'s shells sum to {sum(e['shells'])}, not its {e['number']} electrons")
    # A space between every subshell, or "[Xe] 5d16s2" reads as one term.
    check(not re.search(r"\d\d[spdf]", e["configShort"]),
          f"{e['symbol']}'s short configuration is missing a space: {e['configShort']!r}")

family_names = set(re.findall(r'"([^"]+)"', re.search(r"const familyOrder = \[(.*?)\];", theme_js, re.S).group(1)))
for e in elements:
    check(e["category"] in family_names,
          f"{e['symbol']} is a {e['category']!r}, which has no colour slot")
check(len(family_names) == 10, f"{len(family_names)} families, not the 10 the palette is stepped for")

# Chemistry that is not going to change, pinned so a regenerate cannot rewrite it.
check(by_symbol["Cr"]["configShort"] == "[Ar] 3d5 4s1",
      f"chromium's anomalous configuration is now {by_symbol['Cr']['configShort']!r}")
check(by_symbol["Cu"]["configShort"] == "[Ar] 3d10 4s1",
      f"copper's anomalous configuration is now {by_symbol['Cu']['configShort']!r}")
check(by_symbol["H"]["category"] == "nonmetal", "hydrogen is being coloured as a group-1 metal")
check(by_symbol["He"]["category"] == "noble gas", "helium is not a noble gas")
for symbol in ("F", "Cl", "Br", "I", "At"):
    check(by_symbol[symbol]["category"] == "halogen", f"{symbol} is not filed as a halogen")

# The source once glued a mass's uncertainty digit on: iron was 55.8452.
for symbol, mass in (("Fe", 55.845), ("Cu", 63.546), ("Zn", 65.38), ("Pb", 207.2)):
    check(by_symbol[symbol]["mass"] == mass, f"{symbol}'s mass is {by_symbol[symbol]['mass']}, not {mass}")
for symbol in ("C", "P", "As"):
    check(by_symbol[symbol]["melt"] is not None, f"{symbol} has no melting point")

affinities = [(e["electronAffinity"], e["symbol"]) for e in elements if e["electronAffinity"]]
check(max(affinities)[1] == "Cl",
      f"the largest electron affinity (most negative gain enthalpy) is {max(affinities)[1]}, not chlorine")

period2 = [e for e in elements if e["period"] == 2 and e["radiusEmpirical"] and e["group"] <= 17]
radii = [e["radiusEmpirical"] for e in sorted(period2, key=lambda e: e["group"])]
check(radii == sorted(radii, reverse=True),
      f"period-2 atomic radii no longer decrease across the period: {radii}")

# Gases are quoted in g/L and everything else in g/cm3; mixing them up prints
# oxygen as denser than aluminium.
for e in elements:
    if e["density"] is None:
        continue
    expected = "g/L" if e["phase"] == "Gas" else "g/cm3"
    check(e["densityUnit"] == expected,
          f"{e['symbol']} is a {e['phase']} quoted in {e['densityUnit']}")


# --- 2. the colour scales ---------------------------------------------------

def palette(name):
    match = re.search(rf"const {name} = \[(.*?)\];", theme_js, re.S)
    return re.findall(r'"(#[0-9a-f]{6})"', match.group(1)) if match else []


# These exact values passed the validator; changing one means re-running it.
expected = {
    "familyDark": ["#8c4e49", "#bb875f", "#736033", "#7aa06d", "#3a725e",
                   "#59a2ac", "#38658f", "#908bc5", "#765281", "#bc7e9b"],
    "familyLight": ["#8a4c48", "#d7a178", "#725f32", "#94bb87", "#3a715d",
                    "#6bbec8", "#36648e", "#aba6e1", "#745180", "#d898b5"],
    "blockDark": ["#af6f3f", "#60b687", "#5084d8", "#c867a1"],
    "blockLight": ["#8d5530", "#6bc598", "#3661aa", "#ce77aa"],
    "trendDark": ["#385672", "#446889", "#517aa1", "#5f8dba", "#6da1d3", "#7bb5e8", "#89c8ec"],
    "trendLight": ["#b3d5f1", "#98bfe4", "#7ea9d2", "#6593c1", "#4c7faf", "#346a9d", "#29568c"],
}
for name, want in expected.items():
    got = palette(name)
    check(got == want,
          f"{name} was edited by hand -- it was validated as {want}, it is now {got}. "
          "Re-run the data-viz validator before changing a step.")

check(len(palette("familyDark")) == len(family_names),
      "the family palette has a different number of slots than there are families")
check(len(palette("trendDark")) == 7, "the trend ramp is no longer 7 steps")
# Both modes are stepped separately rather than flipped, so neither list may be
# the other reversed.
check(palette("trendDark") != list(reversed(palette("trendLight"))),
      "the light ramp is the dark one reversed -- each mode is stepped for its own surface")


# --- 3. the ramp, as the page runs it ---------------------------------------

def run_js(expression):
    """What the page's two libraries make of an expression."""
    source = "\n".join(js.replace(".pragma library", "") for js in (data_js, theme_js))
    done = subprocess.run(["node", "-"], input=f"{source}\nconsole.log(JSON.stringify({expression}));",
                          capture_output=True, text=True, check=True)
    return json.loads(done.stdout)


cases = [
    (5, 0, 10, False, 3), (0, 0, 10, False, 0), (10, 0, 10, False, 6),
    (-50, 0, 10, False, 0), (999, 0, 10, False, 6),  # off both ends
    (1, 1, 1, False, 0),                             # a domain of one value
    (0.00009, 0.00009, 22.6, True, 0), (22.6, 0.00009, 22.6, True, 6),
    (5, 0, 10, True, 3),                             # log asked for, zero low
    (None, 0, 10, False, 0),                         # nothing measured
]
steps = run_js(f"{json.dumps(cases)}.map(c => rampStep(c[0], c[1], c[2], c[3]))")
for case, step in zip(cases, steps):
    check(step == case[4], f"rampStep{case[:4]} is {step}, not {case[4]}")

trends = run_js("modes.filter(m => m.key).map(m => ({ id: m.id, domain: trendDomain(elements, m), "
                "values: elements.map(e => trendValue(e, m)) }))")
for trend in trends:
    measured = [v for v in trend["values"] if v is not None]
    check(len(measured) > 80, f"{trend['id']} colours only {len(measured)} elements")
    check((trend["domain"]["min"], trend["domain"]["max"]) == (min(measured), max(measured)),
          f"{trend['id']}'s ends are not its smallest and largest value")

# The data quotes gases in g/L; on the one ramp every gas is lighter than every solid.
density = next(t for t in trends if t["id"] == "density")["values"]
gases = [v for v, e in zip(density, elements) if v is not None and e["phase"] == "Gas"]
others = [v for v, e in zip(density, elements) if v is not None and e["phase"] != "Gas"]
check(max(gases) < min(others), "the density colouring mixes g/L with g/cm3")

shapes = set(run_js("Object.keys(familyShapes)"))
check(shapes == family_names, f"families without a shape: {sorted(family_names - shapes)}")

if fail:
    print(f"check-periodic-table.py: {len(fail)} finding(s)\n")
    for f in fail[:40]:
        print(f"  FAIL  {f}")
    if len(fail) > 40:
        print(f"  ... and {len(fail) - 40} more")
    sys.exit(1)
print(f"check-periodic-table.py: ok ({len(elements)} elements)")
