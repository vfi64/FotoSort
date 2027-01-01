#!/usr/bin/env python3
"""Verify repeat imports with the native importer and disposable fixtures."""
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import unittest
import zlib


class ImportLedgerTests(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory(prefix="FotoSort-import-ledger-")
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name).resolve()
        self.source = self.root / "source"
        self.target = self.root / "target"
        self.source.mkdir()
        self.target.mkdir()
        self.year = self.target / "2020"
        self.plan = self.root / "plan.json"
        self.env = dict(os.environ, FOTOSORT_UI_LANGUAGE="en")
        self.env.pop("FOTOSORT_TEST_CRASH", None)

    def importer(self, *args, status=0, crash=None):
        env = self.env if crash is None else dict(self.env, FOTOSORT_TEST_CRASH=crash)
        result = subprocess.run([self.binary, *map(str, args)], capture_output=True,
                                text=True, timeout=30, env=env)
        self.assertEqual(result.returncode, status, result.stderr or result.stdout)
        return result.stdout.strip()

    def import_files(self):
        self.importer("analyze", self.source, self.target, "2020", self.plan)
        return self.importer("execute", self.plan)

    def write_source(self, name="20200714.jpg", content=b"original photo"):
        (self.source / name).write_bytes(content)
        day = name[4:6] + "-" + name[6:8]
        return self.year / day / name

    def journal(self):
        return {p.name: p.read_bytes() for p in (self.year / ".fotosort-journal").glob("*.json")}

    def assert_report(self, report, new, present, historical):
        self.assertEqual(report, f"Import: {new} new; {present} already present; "
                                 f"{historical} previously imported (e.g. deleted, moved or edited)")

    def test_cache_and_read_only_addition_preview(self):
        progress = self.root / "progress.json"
        self.env.update(FOTOSORT_IMPORT_CACHE=str(self.root / "cache"),
                        FOTOSORT_IMPORT_PROGRESS=str(progress))
        original = self.source / "20200714.jpg"
        destination = self.write_source(content=b"synthetic A")
        args = ("analyze", self.source, self.target, "2020", self.plan)
        self.importer(*args)
        self.assertEqual(json.loads(progress.read_text())["bytesRead"], original.stat().st_size)
        self.assertEqual(json.loads(self.importer("additions", self.plan)), {"new": 1, "known": 0})
        self.assertFalse(self.year.exists())
        self.assert_report(self.importer("execute", self.plan), 1, 0, 0)
        self.assertEqual(destination.read_bytes(), original.read_bytes())
        self.importer(*args)
        self.assertEqual(json.loads(progress.read_text())["bytesRead"], 0)
        self.assertEqual(json.loads(self.importer("additions", self.plan)), {"new": 0, "known": 1})
        self.importer("additions", self.plan)
        self.assertEqual(json.loads(progress.read_text())["bytesRead"], 0)
        before = original.stat()
        original.write_bytes(b"synthetic B")
        os.utime(original, ns=(before.st_atime_ns, before.st_mtime_ns))
        self.importer(*args)
        self.assertEqual(json.loads(progress.read_text())["bytesRead"], original.stat().st_size)
        self.assertEqual(json.loads(self.importer("additions", self.plan)), {"new": 1, "known": 0})
        self.assertEqual(destination.read_bytes(), b"synthetic A")

    def test_cancel_during_copy_cleans_the_partial_and_allows_retry(self):
        target = self.write_source()
        self.importer("analyze", self.source, self.target, "2020", self.plan)
        progress = self.root / "progress.json"
        env = dict(self.env, FOTOSORT_IMPORT_PROGRESS=str(progress), FOTOSORT_TEST_CRASH="wait-for-cancel")
        with subprocess.Popen([self.binary, "execute", self.plan], env=env,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE) as worker:
            deadline = time.monotonic() + 4
            while time.monotonic() < deadline:
                if progress.exists() and json.loads(progress.read_text())["stage"] == "test-partial":
                    break
                time.sleep(0.02)
            else:
                worker.kill()
                self.fail("importer did not reach the artificial copy interruption")
            progress.with_suffix(".json.cancel").touch()
            worker.communicate(timeout=2)
            self.assertEqual(worker.returncode, 1)
        self.assertFalse(target.exists())
        self.assertFalse(list(self.year.rglob("*.part")))
        self.assert_report(self.importer("execute", self.plan), 1, 0, 0)
        self.assertTrue(target.is_file())

    def test_cache_survives_an_interrupted_scan(self):
        progress = self.root / "progress.json"
        self.env.update(FOTOSORT_IMPORT_CACHE=str(self.root / "cache"),
                        FOTOSORT_IMPORT_PROGRESS=str(progress))
        self.write_source(content=b"already read")
        self.write_source("20200715.jpg", content=b"still to read")
        args = ("analyze", self.source, self.target, "2020", self.plan)
        self.importer(*args, status=77, crash="after-first-cache-record")
        self.assertFalse(self.plan.exists())
        self.importer(*args)
        self.assertEqual(json.loads(progress.read_text())["bytesRead"], len(b"still to read"))
        self.assert_report(self.importer("execute", self.plan), 2, 0, 0)

    def test_cache_volume_identity(self):
        self.assertEqual(self.importer("--cache-volume-selftest"), "CACHE VOLUME PASS")

    def test_missing_source_reports_an_error_without_touching_project(self):
        self.write_source()
        self.assert_report(self.import_files(), 1, 0, 0)
        journal = self.journal()
        self.source.rename(self.root / "disconnected")
        self.importer("analyze", self.source, self.target, "2020", self.plan, status=1)
        self.assertEqual(self.journal(), journal)

    def test_annual_destination_may_be_a_sibling_of_source(self):
        self.target = self.root
        self.year = self.target / "2020"
        original = self.source / "20200714.jpg"
        original.write_bytes(b"synthetic photo")
        self.assert_report(self.import_files(), 1, 0, 0)
        self.assertEqual(original.read_bytes(), b"synthetic photo")
        self.assertEqual((self.year / "07-14" / original.name).read_bytes(), original.read_bytes())
        nested = self.year / "Originals"
        nested.mkdir()
        self.importer("analyze", nested, self.target, "2020", self.plan, status=1)

    def test_moved_year_keeps_completed_history(self):
        copied = self.write_source()
        self.import_files()
        copied.unlink()
        records = self.journal()
        new_parent = self.root / "moved"
        new_parent.mkdir()
        self.year.rename(new_parent / "2020")
        self.target = new_parent
        self.year = new_parent / "2020"
        self.assert_report(self.import_files(), 0, 0, 1)
        self.assertEqual(self.journal(), records)

    def test_moved_year_does_not_recover_incomplete_old_paths(self):
        self.write_source()
        self.importer("analyze", self.source, self.target, "2020", self.plan)
        self.importer("execute", self.plan, status=77, crash="partial")
        records = self.journal()
        new_parent = self.root / "moved"
        new_parent.mkdir()
        self.year.rename(new_parent / "2020")
        self.target = new_parent
        self.year = new_parent / "2020"
        self.importer("analyze", self.source, self.target, "2020", self.plan)
        self.importer("execute", self.plan, status=1)
        self.assertEqual(self.journal(), records)
        self.assertTrue(list(self.year.rglob("*.part")))

    def test_deleted_file_does_not_recreate_its_day(self):
        file = self.write_source()
        self.import_files()
        records = self.journal()
        shutil.rmtree(file.parent)
        report = self.import_files()
        self.assertFalse(file.parent.exists(), "A deleted file must not be copied back or recreate its day")
        self.assertEqual(self.journal(), records)
        self.assert_report(report, 0, 0, 1)
        self.env["FOTOSORT_UI_LANGUAGE"] = "de"
        self.assertEqual(self.import_files(),
                         "Import: 0 neu; 0 bereits vorhanden; 1 früher importiert (z. B. gelöscht, verschoben oder bearbeitet)")

    def test_file_moved_out_of_the_year_stays_moved(self):
        file = self.write_source()
        self.import_files()
        records = self.journal()
        destination = self.root / "moved.jpg"
        file.rename(destination)
        report = self.import_files()
        self.assertFalse(file.exists(), "A file moved out of the year must not be copied back")
        self.assertEqual(destination.read_bytes(), b"original photo")
        self.assertEqual(self.journal(), records)
        self.assert_report(report, 0, 0, 1)

        # A period keeps its history across years, including years with no new entries in this plan.
        period_folder = self.root / "Trip"
        period_folder.mkdir()
        period = json.dumps({"name": "Trip", "start": "2020-07-14", "end": "2021-07-14"})
        self.importer("analyze-period", self.source, period_folder, period, self.plan)
        self.importer("execute", self.plan)
        old = period_folder / "2020/07-14/20200714.jpg"
        old.rename(self.root / "moved-from-period.jpg")
        (self.source / "20200714.jpg").rename(self.source / "20210714.jpg")
        self.importer("analyze-period", self.source, period_folder, period, self.plan)
        self.assert_report(self.importer("execute", self.plan), 0, 0, 1)
        self.assertFalse((period_folder / "2021/07-14").exists())

    def test_edit_does_not_create_an_original_copy(self):
        file = self.write_source()
        self.import_files()
        records = self.journal()
        file.write_bytes(b"edited working file")
        report = self.import_files()
        self.assertEqual(file.read_bytes(), b"edited working file")
        self.assertEqual(list(file.parent.glob("*.jpg")), [file], "The original must not return as a suffixed copy")
        self.assertEqual(self.journal(), records)
        self.assert_report(report, 0, 0, 1)

    def test_interrupted_import_remains_eligible(self):
        file = self.write_source()
        self.importer("analyze", self.source, self.target, "2020", self.plan)
        for crash, state in (("partial", "intent"), ("published", "verified")):
            with self.subTest(crash=crash):
                self.importer("execute", self.plan, status=77, crash=crash)
                self.assertIn(state, {json.loads(v)["status"] for v in self.journal().values()})
                if crash == "published":
                    self.assertTrue(file.is_file())
                    file.unlink()
                else:
                    self.assertFalse(file.exists())
        report = self.import_files()
        self.assertEqual(file.read_bytes(), b"original photo")
        self.assertFalse(list(self.year.rglob("*.part")))
        self.assertEqual(sorted(json.loads(v)["status"] for v in self.journal().values()),
                         ["complete", "recovered", "recovered"])
        self.assert_report(report, 1, 0, 0)

    def test_new_and_existing_files_are_counted_separately(self):
        removed = self.write_source()
        self.import_files()
        removed.unlink()
        present = self.write_source("20200715.jpg", b"legacy file with no journal")
        present.parent.mkdir()
        present.write_bytes(b"legacy file with no journal")
        new = self.write_source("20200716.jpg", b"new capture")
        report = self.import_files()
        self.assertEqual(new.read_bytes(), b"new capture")
        self.assertEqual(list(present.parent.glob("*.jpg")), [present])
        self.assertFalse(removed.exists())
        self.assert_report(report, 1, 1, 1)

    def test_two_names_for_the_same_content_make_one_import(self):
        first = self.write_source("20200714-a.jpg")
        second = self.write_source("20200714-b.jpg")
        report = self.import_files()
        self.assertTrue(first.exists())
        self.assertFalse(second.exists())
        records = self.journal()
        self.assertEqual(len(records), 1)
        self.assert_report(report, 1, 1, 0)
        first.unlink()
        self.assert_report(self.import_files(), 0, 0, 2)
        self.assertFalse(first.exists() or second.exists())
        self.assertEqual(self.journal(), records)

    def test_rotated_png_does_not_create_an_original_copy(self):
        def png(width, height, rows):
            def chunk(kind, payload):
                return (struct.pack(">I", len(payload)) + kind + payload +
                        struct.pack(">I", zlib.crc32(kind + payload)))
            header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
            return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) +
                    chunk(b"IDAT", zlib.compress(b"".join(b"\0" + row for row in rows))) + chunk(b"IEND", b""))

        red, blue = b"\xff\0\0", b"\0\0\xff"
        file = self.write_source("20200714.png", png(2, 1, [red + blue]))
        self.import_files()
        records = self.journal()
        rotated = png(1, 2, [red, blue])
        file.write_bytes(rotated)
        report = self.import_files()
        self.assertEqual(file.read_bytes(), rotated)
        self.assertEqual(list(file.parent.glob("*.png")), [file], "Rotation must not resurrect the unrotated PNG")
        self.assertEqual(self.journal(), records)
        self.assert_report(report, 0, 0, 1)


if __name__ == "__main__":
    ImportLedgerTests.binary = Path(sys.argv.pop(1)).resolve()
    unittest.main(testRunner=unittest.TextTestRunner(stream=sys.stdout, verbosity=2))
