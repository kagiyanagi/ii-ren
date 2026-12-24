#!/usr/bin/env python3
"""Who game_priority.py takes for the game, for an app and for neither. No cgroup is touched."""
import importlib.util
import pathlib
import unittest
from unittest import mock

PATH = pathlib.Path(__file__).resolve().parents[1] / "gameMode" / "game_priority.py"
spec = importlib.util.spec_from_file_location("game_priority", PATH)
gp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gp)

# Hyprland 10 > shell 11 > helper 12 | launcher 20 > wrapper 21 > game 22
# wineserver 30 (its own parent is 1) | terminal 40 > build 41 | browser 50, in a scope of its own
PARENTS = {10: 1, 11: 10, 12: 11, 20: 1, 21: 20, 22: 21, 30: 1, 40: 1, 41: 40, 50: 1}
PREFIXES = {21: "/pfx", 22: "/pfx", 30: "/pfx"}
UNITS = {50: "app-browser-50.scope"}


def table():
    procs = gp.Processes.__new__(gp.Processes)
    procs.parent, procs.children = dict(PARENTS), {}
    for pid, parent in PARENTS.items():
        procs.children.setdefault(parent, []).append(pid)
    return procs


class Plan(unittest.TestCase):
    def plan(self, **ask):
        with mock.patch.object(gp, "prefix", lambda p: PREFIXES.get(p, "")), \
                mock.patch.object(gp, "unit", lambda p: UNITS.get(p, "")), \
                mock.patch.object(gp.os, "getpid", lambda: 12):
            return gp.plan(ask, table())

    def test_a_proton_game_is_everything_in_its_prefix_but_not_its_launcher(self):
        _, scopes, games = self.plan(game=[22], launcher=[20])
        self.assertEqual(scopes["app-ii-game-22.scope"], {21, 22, 30})
        self.assertEqual(scopes["app-ii-20.scope"], {20})
        self.assertEqual(games, {"app-ii-game-22.scope"})

    def test_an_app_brings_its_children_and_one_with_a_scope_stays_in_it(self):
        _, scopes, _ = self.plan(game=[22], apps=[40, 50])
        self.assertEqual(scopes["app-ii-40.scope"], {40, 41})
        self.assertNotIn("app-ii-50.scope", scopes)

    def test_a_launcher_that_is_also_an_app_is_moved(self):
        _, scopes, _ = self.plan(game=[50], apps=[40], launcher=[40])
        self.assertEqual(scopes["app-ii-40.scope"], {40, 41})

    def test_a_window_of_the_shell_is_no_app(self):
        windows, scopes, _ = self.plan(game=[22], apps=[11])
        self.assertEqual(windows["apps"], [])
        self.assertEqual(set(scopes), {"app-ii-game-22.scope"})

    def test_a_game_that_is_gone_moves_nothing(self):
        _, scopes, games = self.plan(game=[99])
        self.assertEqual((scopes, games), ({}, set()))


if __name__ == "__main__":
    unittest.main()
