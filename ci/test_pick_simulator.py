import json
import os
import subprocess
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PICKER = os.path.join(HERE, "pick_simulator.py")
RT = "com.apple.CoreSimulator.SimRuntime."


def dev(name, udid):
    return {"name": name, "udid": udid, "isAvailable": True, "state": "Shutdown"}


def run_picker(devices, sdk):
    proc = subprocess.run(
        [sys.executable, PICKER, "--sdk", sdk, "--want", "27.2"],
        input=json.dumps({"devices": devices}),
        capture_output=True,
        text=True,
    )
    return proc


class PickSimulatorTests(unittest.TestCase):
    def test_AC35_prefers_iphone_17_on_newest_runtime(self):
        devices = {
            RT + "iOS-26-1": [dev("iPhone 17", "OLD-17"), dev("iPhone 16", "OLD-16")],
            RT + "iOS-27-2": [
                dev("iPhone 17 Pro", "NEW-17PRO"),
                dev("iPhone 17", "NEW-17"),
                dev("iPad Pro", "NEW-IPAD"),
            ],
            RT + "watchOS-27-2": [dev("iPhone Watch Fake", "WATCH")],
        }
        p = run_picker(devices, "27.2")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(p.stdout.strip().split("\t"), ["NEW-17", "iPhone 17", "27.2", "27.2"])

    def test_AC35_falls_back_to_first_iphone_when_no_iphone_17(self):
        devices = {RT + "iOS-27-0": [dev("iPhone 16e", "A"), dev("iPhone 16 Pro", "B")]}
        p = run_picker(devices, "27.2")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(p.stdout.strip().split("\t"), ["B", "iPhone 16 Pro", "27.0", "27.0"])

    def test_AC35_deployment_target_is_lowest_of_want_sdk_runtime(self):
        p = run_picker({RT + "iOS-27-2": [dev("iPhone 17", "X")]}, "26.4")
        self.assertEqual(p.stdout.strip().split("\t")[3], "26.4")
        p = run_picker({RT + "iOS-26-10": [dev("iPhone 17", "X")]}, "26.10")
        self.assertEqual(p.stdout.strip().split("\t")[3], "26.10")

    def test_AC35_skips_runtime_newer_than_sdk(self):
        devices = {
            RT + "iOS-26-2": [dev("iPhone 17", "OK")],
            RT + "iOS-27-0": [dev("iPhone 17", "TOO-NEW")],
        }
        p = run_picker(devices, "26.2")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(p.stdout.strip().split("\t"), ["OK", "iPhone 17", "26.2", "26.2"])

    def test_AC35_falls_back_to_newest_runtime_when_all_newer_than_sdk(self):
        p = run_picker({RT + "iOS-27-0": [dev("iPhone 17", "ONLY")]}, "26.2")
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(p.stdout.strip().split("\t"), ["ONLY", "iPhone 17", "27.0", "26.2"])
        self.assertTrue(p.stderr.strip(), "expected a warning on stderr")

    def test_AC35_no_iphone_exits_nonzero(self):
        p = run_picker({RT + "iOS-27-2": [dev("iPad Pro", "P")]}, "27.2")
        self.assertEqual(p.returncode, 1)
        self.assertTrue(p.stderr.strip())


if __name__ == "__main__":
    unittest.main()
