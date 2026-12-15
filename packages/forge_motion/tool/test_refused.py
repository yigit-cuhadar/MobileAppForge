"""validate.py and the pose solver refuse what forge_motion's Dart solver
refuses, with its messages: the cases are test/fixtures/refused.json, which
motion_test.dart reads too.

  python3 -m unittest discover -s tool
"""

import copy
import json
import os
import subprocess
import sys
import tempfile
import unittest

import pose
import recipe

HERE = os.path.dirname(os.path.abspath(__file__))
FIXTURES = os.path.join(HERE, "..", "test", "fixtures")
with open(os.path.join(FIXTURES, "refused.json")) as f:
    REFUSED = json.load(f)


def validate(path, kits=os.path.join(FIXTURES, "kits.json")):
    return subprocess.run(
        [sys.executable, os.path.join(HERE, "validate.py"), "--kits", kits, path],
        capture_output=True,
        text=True,
    )


class Refused(unittest.TestCase):
    def test_the_unchanged_recipe_holds(self):
        result = validate(os.path.join(FIXTURES, "recipes", f"{REFUSED['recipe']}.json"))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_validate_refuses_what_dart_refuses(self):
        base = recipe.load(os.path.join(FIXTURES, "recipes", f"{REFUSED['recipe']}.json"))
        for case in REFUSED["cases"]:
            with self.subTest(case["name"]), tempfile.TemporaryDirectory() as tmp:
                path = os.path.join(tmp, f"{case['name']}.json")
                with open(path, "w") as f:
                    json.dump(recipe.merged(copy.deepcopy(base), case["change"]), f)
                result = validate(path)
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.assertIn(case["error"], result.stdout)

    def test_validate_refuses_a_kit_value_the_kit_does_not_declare(self):
        # Motion throws "unknown value $free" for it too.
        kits = recipe.load(os.path.join(FIXTURES, "kits.json"))
        del kits["tossed_ball"]["values"]["free"]
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "kits.json")
            with open(path, "w") as f:
                json.dump(kits, f)
            result = validate(os.path.join(FIXTURES, "recipes", "toss_and_catch.json"), path)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("kit 'tossed_ball': unknown value $free", result.stdout)

    def test_the_solver_refuses_a_rel_outside_the_trunk(self):
        for rel in pose.TRUNK:
            self.assertEqual(pose.trunk_rel(rel), rel)
        with self.assertRaisesRegex(ValueError, "rel must name a trunk bone: clavicle_L"):
            pose.normalized({"pelvis": [0, 0, 1], "hand": {"rel": "clavicle_L"}, "foot": {}})


if __name__ == "__main__":
    unittest.main()
