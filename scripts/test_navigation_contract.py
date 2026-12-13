"""Regression checks for the native navigation test/build contract."""
import importlib.util
from pathlib import Path
import unittest

from navigation_test_contract import EXPECTED, verify_navigation_result

ROOT = Path(__file__).resolve().parents[1]


def builder():
    spec = importlib.util.spec_from_file_location("fotosort_builder", ROOT / "Prototypes/Integration/build-dmg.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class ProductionBindingTests(unittest.TestCase):
    def test_navigation_suites_are_linked_into_the_apps(self):
        controller, viewer = builder().navigation_sources()
        self.assertIn(ROOT / "Prototypes/Integration/ControllerNavigationTests.swift", controller)
        self.assertIn(ROOT / "Prototypes/Integration/NavigationTests.swift", viewer)
        self.assertIn(ROOT / "Prototypes/Integration/Viewer/Navigation.swift", viewer)
        self.assertIn(ROOT / "Prototypes/Integration/main.swift", controller)


class ResultContractTests(unittest.TestCase):
    def output(self, suite="viewer"):
        return "\n".join(["PASS: " + i + " check" for i in sorted(EXPECTED[suite])] +
                         [f"NAVIGATION {suite.upper()} PASS {len(EXPECTED[suite])}"])

    def test_complete_native_results(self):
        for suite in EXPECTED:
            self.assertEqual(verify_navigation_result(suite, self.output(suite)), sorted(EXPECTED[suite]))

    def test_rejects_missing_duplicate_unknown_checks_and_completion(self):
        good = self.output()
        lines = good.splitlines()
        for bad in ["\n".join(lines[1:]), good + "\n" + lines[0],
                    good + "\nPASS: V99 unexpected", "\n".join(lines[:-1]),
                    good + "\n" + lines[-1], good + "\nPASS: malformed", good + "\nFAIL: hidden"]:
            with self.subTest(output=bad[-80:]), self.assertRaises(RuntimeError):
                verify_navigation_result("viewer", bad)

    def test_nonzero_exit_cannot_pass_even_with_complete_stdout(self):
        with self.assertRaises(RuntimeError):
            verify_navigation_result("viewer", self.output(), 1)

    def test_historical_case_ids_preserved_once(self):
        viewer, controller = EXPECTED["viewer"], EXPECTED["controller"]
        self.assertFalse(viewer & controller)
        historical = {i[:3] for i in viewer | controller if i.startswith("T")}
        self.assertEqual(historical, {f"T{i:02d}" for i in range(1, 38)})


if __name__ == "__main__":
    unittest.main()
