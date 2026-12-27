"""Check sample accounting without measuring or pinning a real process."""

import contextlib
import csv
import io
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import profile_shootout


class ShootoutTests(unittest.TestCase):
    a = "one,100,500,7\n"
    b = "two,200,600,8\n"

    def run_samples(self, observations):
        with tempfile.TemporaryDirectory() as directory:
            out = Path(directory) / "raw.csv"
            args = ["shootout", "--samples", "2", "--out", str(out), "cc=x", "ref=y"]
            with patch.object(sys, "argv", args), \
                    patch("os.sched_getaffinity", return_value={3, 4}), \
                    patch("os.sched_setaffinity") as pin, \
                    patch("subprocess.check_output", side_effect=observations) as run, \
                    contextlib.redirect_stdout(io.StringIO()):
                profile_shootout.main()
            pin.assert_called_once_with(0, {3})
            self.assertEqual([call.args[0] for call in run.call_args_list],
                             [["x"], ["y"], ["y"], ["x"]])
            with out.open() as stream:
                return list(csv.DictReader(stream))

    def test_alternate_profiles_with_different_apis(self):
        rows = self.run_samples([self.a + self.b, self.a, self.a, self.b + self.a])
        self.assertEqual([r["case"] for r in rows], ["one", "two", "one", "one", "two", "one"])
        self.assertEqual([r["sample"] for r in rows], ["1"] * 3 + ["2"] * 3)

    def test_duplicate_cannot_mask_missing_sample(self):
        with self.assertRaisesRegex(ValueError, "duplicate"):
            self.run_samples([self.a * 2 + self.b, self.b, self.b, self.b])
        with self.assertRaisesRegex(ValueError, "changed cases"):
            self.run_samples([self.a + self.b, self.a, self.a, self.a])

    def test_reject_unusable_results(self):
        for output, error in [("", "no samples"), ("one,0,500,7", "invalid timing"),
                              ("one,100,0,7", "invalid timing"),
                              ("one,100,500,9", "different results"),
                              ("one,99,500,7", "different results")]:
            with self.subTest(output=output), self.assertRaisesRegex(ValueError, error):
                self.run_samples([self.a, output])


if __name__ == "__main__":
    unittest.main()
