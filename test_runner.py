import sys
import time
import unittest
from pathlib import Path

from run_tests import find_godot, run_one


class StrengthTests(unittest.TestCase):
    def test_strict_margin(self):
        import strength_report as report
        self.assertEqual(report.verdict([120, 125, None, 100, 110]), "Ничья")
        self.assertEqual(report.verdict([120, 126, None, 100, 110]), "Берёза")
        self.assertEqual(report.verdict([120, 114, None, 100, 110]), "Альтернатива")
        self.assertEqual(report.verdict([0, None, None, None, None]), "Только альтернатива")
        self.assertEqual(report.verdict([None] * 5), "Нет диапазона")

    def test_absent_range_keeps_null_before_csv_export(self):
        import strength_report as report
        self.assertIsNone(report.degree(None))
        self.assertEqual(report.degree(0), 0)

    def test_grid_check(self):
        import strength_report as report
        report.validate([0] * 75, [1] * 75, 0)
        for invalid in [[-1] * 75, [2] * 75, [0] * 74, [1, 0] + [1] * 73]:
            with self.assertRaises(ValueError):
                report.validate([0] * 75, invalid, 0)


class RunnerTests(unittest.TestCase):
    def test_nonzero_exit_fails(self):
        self.assertFalse(run_one([sys.executable, "-c", "raise SystemExit(3)"], 10)[0])

    def test_script_error_fails_even_with_exit_zero(self):
        self.assertFalse(run_one([sys.executable, "-c", "print('SCRIPT ERROR: x')"], 10)[0])

    def test_hang_is_stopped(self):
        start = time.monotonic()
        ok, log = run_one([sys.executable, "-c", "import time; time.sleep(60)"], 1)
        self.assertFalse(ok)
        self.assertIn("timeout", log)
        self.assertLess(time.monotonic() - start, 10)

    def test_missing_godot_explains(self):
        with self.assertRaisesRegex(SystemExit, "--godot"):
            find_godot("no/such/godot.exe", Path("."))

    def test_success(self):
        self.assertTrue(run_one([sys.executable, "-c", "print('ok')"], 10)[0])
