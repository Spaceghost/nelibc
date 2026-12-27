"""Check sample accounting without measuring or pinning a real process."""

import contextlib
import csv
import io
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import compare_profile_shootouts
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
                              ("one,100,500,", "missing checksum"),
                              ("one,100,500,9", "different results"),
                              ("one,99,500,7", "different results")]:
            with self.subTest(output=output), self.assertRaisesRegex(ValueError, error):
                self.run_samples([self.a, output])


class ComparisonTests(unittest.TestCase):
    a = "one,cc,2,1,1000,1232,7\n"
    b = "one,cc,2,2,1000,1236,7\n"
    c = "one,ref,2,1,1000,1000,7\n"
    d = "one,ref,2,2,1000,1200,7\n"

    def compare(self, other):
        with tempfile.TemporaryDirectory() as directory:
            before = Path(directory)
            after = before / "repeat"
            after.mkdir()
            header = ",".join(profile_shootout.RAW_FIELDS) + "\n"
            (before / "example.csv").write_text(header + self.a + self.b + self.c + self.d)
            (after / "example.csv").write_text(header + other)
            return compare_profile_shootouts.compare(before, after, ["example"], 2)

    def test_pairs_by_name_and_uses_unrounded_medians(self):
        rows = self.compare(self.d + self.c + self.b + self.a.replace("1232", "1236"))
        self.assertEqual(rows, [
            ("example", "one", "cc", 1000, 2, "1.23", "1.24", "0.16"),
            ("example", "one", "ref", 1000, 2, "1.10", "1.10", "0.00"),
        ])

    def test_reject_incomparable_runs(self):
        full = self.a + self.b + self.c + self.d
        for raw, error in [
            ("", "no observations"), ("invalid\n", "malformed"),
            (self.a + self.b, "cases or profiles"),
            (full.replace(",7\n", ",\n"), "missing checksum"),
            (full + self.b, "duplicate"), (full + self.b.replace(",2,2,", ",2,3,"), "invalid"),
            (self.a + self.c + self.d, "incomplete"),
            (full.replace(",2,", ",3,", 1), "changed CPU"),
            (full.replace(",2,1,", ",4,1,").replace(",2,2,", ",4,2,"), "different CPUs"),
            (full.replace(",7\n", ",8\n", 1), "different results"),
            (full.replace(",7\n", ",8\n"), "call count or checksum"),
            (full.replace(",1000,", ",999,"), "call count or checksum"),
            (full.replace("1232", "0"), "invalid"), (full.replace("1232", "bad"), "invalid"),
        ]:
            with self.subTest(raw=raw), self.assertRaisesRegex(ValueError, error):
                self.compare(raw)


if __name__ == "__main__":
    unittest.main()
