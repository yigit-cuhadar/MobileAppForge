import glob
import os
import re
import unittest

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")


class FlutterPin(unittest.TestCase):
    def test_every_workflow_pins_the_same_flutter_version(self):
        pins = {}
        for pattern in (".github/workflows/*.yml", "template/.github/workflows/*.yml"):
            for path in glob.glob(os.path.join(ROOT, pattern)):
                with open(path, encoding="utf-8") as f:
                    for version in re.findall(r"flutter-version: *(\S+)", f.read()):
                        pins.setdefault(version, []).append(os.path.relpath(path, ROOT))
        self.assertEqual(len(pins), 1, pins)


if __name__ == "__main__":
    unittest.main()
