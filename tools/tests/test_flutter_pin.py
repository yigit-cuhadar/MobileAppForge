import glob
import os
import re
import unittest

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


class FlutterPin(unittest.TestCase):
    """A cloud session checks with the Flutter version CI checks with."""

    def test_cloud_setup_installs_the_version_the_workflows_pin(self):
        cloud = re.search(r"^FLUTTER_VERSION=(\S+)$", read("tools/cloud_setup.sh"), re.M)
        self.assertIsNotNone(cloud)
        workflows = [
            os.path.relpath(path, ROOT)
            for pattern in (".github/workflows/*.yml", "template/.github/workflows/*.yml")
            for path in glob.glob(os.path.join(ROOT, pattern))
        ]
        pins = {
            rel: version
            for rel in workflows
            for version in re.findall(r"flutter-version: *(\S+)", read(rel))
        }
        self.assertTrue(pins)
        self.assertEqual(pins, dict.fromkeys(pins, cloud.group(1)))


if __name__ == "__main__":
    unittest.main()
