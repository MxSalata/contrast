"""The engine's tests on a fresh copy: with the contest's data files not downloaded yet, the run stops once.

The supplied files are not in the repository, so the first test command of a newcomer runs without them. The tests'
shared file, python/tests/conftest.py, then ends the run with one line that gives the command to download them, in
place of a failure in every test that reads them. Each test here runs pytest on a small copy: that shared file, the
list of the supplied files, and one test.
"""

import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FETCH = "python3 -I python/contrast_dataset/fetch.py data/dataset --route hand"


def copy_with_one_test(tmp_path):
    (tmp_path / "python" / "tests").mkdir(parents=True)
    (tmp_path / "data" / "dataset").mkdir(parents=True)
    shutil.copy(ROOT / "python" / "tests" / "conftest.py", tmp_path / "python" / "tests" / "conftest.py")
    shutil.copy(ROOT / "data" / "dataset" / "SHA256SUMS", tmp_path / "data" / "dataset" / "SHA256SUMS")
    (tmp_path / "python" / "tests" / "test_one.py").write_text("def test_one():\n    assert True\n", encoding="utf-8")
    return tmp_path


def listed_files():
    lines = (ROOT / "data" / "dataset" / "SHA256SUMS").read_text(encoding="utf-8").splitlines()
    return [line.split()[-1].lstrip("*") for line in lines if line.strip()]


def run_pytest(root, *args):
    done = subprocess.run([sys.executable, "-m", "pytest", "-p", "no:cacheprovider", "-q", *args], cwd=root,
                          capture_output=True, text=True, check=False)
    return done.returncode, done.stdout + done.stderr


def test_without_the_data_files_the_run_stops_once_with_the_fetch_line(tmp_path):
    root = copy_with_one_test(tmp_path)
    code, out = run_pytest(root, "python/tests")
    assert code != 0, out
    assert out.count(FETCH) == 1, out
    assert "the contest's data files are not in data/dataset/ (" + str(len(listed_files())) + " missing, first " in out, out
    assert "passed" not in out and "failed" not in out, out


def test_a_single_test_file_stops_the_same_way(tmp_path):
    root = copy_with_one_test(tmp_path)
    code, out = run_pytest(root, "python/tests/test_one.py")
    assert code != 0, out
    assert out.count(FETCH) == 1, out


def test_one_missing_file_is_named(tmp_path):
    root = copy_with_one_test(tmp_path)
    names = listed_files()
    for name in names[1:]:
        (root / "data" / "dataset" / name).write_text("", encoding="utf-8")
    code, out = run_pytest(root, "python/tests")
    assert code != 0, out
    assert "(1 missing, first " + names[0] + ")" in out, out


def test_with_every_file_there_the_tests_run(tmp_path):
    root = copy_with_one_test(tmp_path)
    for name in listed_files():
        (root / "data" / "dataset" / name).write_text("", encoding="utf-8")
    code, out = run_pytest(root, "python/tests")
    assert code == 0, out
    assert "1 passed" in out, out
    assert FETCH not in out, out
