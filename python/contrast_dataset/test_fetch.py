"""Tests of fetch.py against a local HTTP server on 127.0.0.1 that serves small files with their own SHA256SUMS.

Run with no network, from the repository root:
    python3 -I -m unittest discover -s python/contrast_dataset -p "test_*.py" -v
Each case gets a fresh folder named data/dataset in a temporary directory, so the lines name it as the build does.
"""

import hashlib
import http.server
import io
import os
import pathlib
import socket
import ssl
import struct
import sys
import tempfile
import threading
import time
import unittest
import unittest.mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import fetch  # noqa: E402

FILES = {
    "alpha.csv": b"Id,Name\r\n1,one\r\n2,two\r\n" * 40,
    "beta.csv": b"Id,Qty\r\n1,10\r\n" * 300,
    "gamma.csv": b"Id\r\n" + b"7\r\n" * 900,
}
TREE = "https://github.com/isc-chlangle/sc-developer-contest-setup/tree/90f15b90705043aab2cd79092db925acc3604a62/dataset"


class Server:
    """A threaded HTTP server; behaviour[name] says how a request for that file is answered."""

    def __init__(self):
        self.requests = []
        self.behaviour = {}
        self.calls = {}
        owner = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_GET(self):
                name = self.path.rsplit("/", 1)[-1]
                owner.requests.append(name)
                owner.calls[name] = owner.calls.get(name, 0) + 1
                how = owner.behaviour.get(name, "ok")
                body = FILES.get(name, b"")
                if callable(how):
                    how(self, name, body, owner.calls[name])
                    return
                if how == "404":
                    self.send_error(404)
                    return
                if how == "503":
                    self.send_error(503)
                    return
                if how == "wrong":
                    body = body[:-1] + (b"X" if body[-1:] != b"X" else b"Y")
                if how == "short":
                    self.send_response(200)
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body[: len(body) // 2])
                    self.wfile.flush()
                    self.close_connection = True
                    return
                if how == "silent":
                    time.sleep(3)
                    return
                if how == "trickle":
                    self.send_response(200)
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    for i in range(len(body)):
                        try:
                            self.wfile.write(body[i:i + 1])
                            self.wfile.flush()
                        except OSError:
                            return
                        time.sleep(0.2)
                    return
                if how == "away":
                    self.send_response(302)
                    self.send_header("Location", "http://example.org/" + name)
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                self.send_response(200)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        self.httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.httpd.daemon_threads = True
        self.httpd.block_on_close = False
        self.base = "http://127.0.0.1:%d/repo/commit/dataset/" % self.httpd.server_address[1]
        self.thread = threading.Thread(target=self.httpd.serve_forever, daemon=True)
        self.thread.start()

    def stop(self):
        self.httpd.shutdown()
        self.httpd.server_close()


def reset(handler):
    """Ends the handler's connection with a reset rather than a close, as a dropped connection does."""
    handler.connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
    handler.wfile.close()
    handler.rfile.close()
    handler.connection.close()
    handler.wfile, handler.rfile = io.BytesIO(), io.BytesIO()
    handler.close_connection = True


def closed_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
    s.close()
    return port


class FetchTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.folder = os.path.join(self.tmp.name, "data", "dataset")
        os.makedirs(self.folder)
        with open(os.path.join(self.folder, "SHA256SUMS"), "w", encoding="utf-8", newline="\n") as f:
            for name, body in FILES.items():
                f.write("%s  %s\n" % (hashlib.sha256(body).hexdigest(), name))
        self.server = Server()
        self.lines = []

    def tearDown(self):
        self.server.stop()
        self.tmp.cleanup()

    def run_main(self, *args, base=None, **options):
        options.setdefault("timeout", 2)
        return fetch.main([self.folder, *args], base=base or self.server.base, say=self.lines.append, **options)

    def present(self):
        return sorted(n for n in os.listdir(self.folder) if n != "SHA256SUMS")

    def assertNoLeftovers(self, *names):
        self.assertEqual(self.present(), sorted(names), "only these files in the folder, no temporary file left")

    def test_download_and_rename(self):
        code = self.run_main()
        self.assertEqual(code, 0)
        self.assertNoLeftovers(*FILES)
        for name, body in FILES.items():
            self.assertEqual(pathlib.Path(self.folder, name).read_bytes(), body)
        self.assertEqual(self.lines[0], "contrast dataset: alpha.csv downloaded, %s bytes, SHA-256 matches"
                         % format(len(FILES["alpha.csv"]), ","))
        self.assertEqual(self.lines[-1], "contrast dataset: the contest's 3 data files are in place, from "
                         "github.com/isc-chlangle/sc-developer-contest-setup at commit 90f15b9, each checked against "
                         "data/dataset/SHA256SUMS")
        self.assertEqual(len(self.lines), 4)

    def test_present_files_with_server_stopped(self):
        for name, body in FILES.items():
            pathlib.Path(self.folder, name).write_bytes(body)
        self.server.stop()
        code = self.run_main(base="http://127.0.0.1:%d/x/" % closed_port())
        self.assertEqual(code, 0)
        self.assertEqual(self.server.requests, [])
        self.assertEqual(self.lines[0], "contrast dataset: alpha.csv already in data/dataset, SHA-256 matches")
        self.assertEqual(self.lines[-1], "contrast dataset: the 3 files in data/dataset match data/dataset/SHA256SUMS, "
                         "so nothing was downloaded")
        self.server = Server()

    def test_present_file_that_differs_is_replaced(self):
        for name, body in FILES.items():
            pathlib.Path(self.folder, name).write_bytes(body)
        pathlib.Path(self.folder, "beta.csv").write_bytes(b"changed")
        code = self.run_main()
        self.assertEqual(code, 0)
        self.assertEqual(self.server.requests, ["beta.csv"])
        self.assertEqual(pathlib.Path(self.folder, "beta.csv").read_bytes(), FILES["beta.csv"])
        self.assertIn("contrast dataset: data/dataset/beta.csv differs from data/dataset/SHA256SUMS, so it was "
                      "downloaded instead", self.lines)
        self.assertNoLeftovers(*FILES)

    def test_404(self):
        self.server.behaviour["beta.csv"] = "404"
        code = self.run_main()
        self.assertEqual(code, 3)
        self.assertEqual(self.lines[-1], "contrast dataset failed: the contest's setup repository does not serve "
                         "dataset/beta.csv at commit 90f15b9 (HTTP 404), so the build stopped: the files may have moved; "
                         "put the 3 files in data/dataset/ (data/dataset/SHA256SUMS lists them), then run docker compose "
                         "up -d --wait again.")
        self.assertNoLeftovers("alpha.csv")
        self.assertNotIn("gamma.csv", self.server.requests, "the run stops at the first failure")

    def test_503_twice(self):
        self.server.behaviour["alpha.csv"] = "503"
        code = self.run_main()
        self.assertEqual(code, 3)
        self.assertEqual(self.server.requests, ["alpha.csv", "alpha.csv"], "one retry, then the line")
        self.assertEqual(self.lines, ["contrast dataset failed: 127.0.0.1 answered HTTP 503 for dataset/alpha.csv: wait a "
                                      "few minutes, then run docker compose up -d --wait again. Or download the 3 files "
                                      "yourself from %s into data/dataset/, then run docker compose up -d --wait again."
                                      % TREE])
        self.assertNoLeftovers()

    def test_503_once_then_served(self):
        def once(handler, name, body, n):
            if n == 1:
                handler.send_error(503)
                return
            handler.send_response(200)
            handler.send_header("Content-Length", str(len(body)))
            handler.end_headers()
            handler.wfile.write(body)
        self.server.behaviour["alpha.csv"] = once
        self.assertEqual(self.run_main(), 0)
        self.assertEqual(self.server.calls["alpha.csv"], 2)
        self.assertNoLeftovers(*FILES)

    def test_reset_once_then_served(self):
        def once(handler, name, body, n):
            if n == 1:
                reset(handler)
                return
            handler.send_response(200)
            handler.send_header("Content-Length", str(len(body)))
            handler.end_headers()
            handler.wfile.write(body)
        self.server.behaviour["alpha.csv"] = once
        self.assertEqual(self.run_main(), 0)
        self.assertEqual(self.server.calls["alpha.csv"], 2, "one retry after the reset")
        self.assertNoLeftovers(*FILES)

    def test_reset_twice(self):
        self.server.behaviour["alpha.csv"] = lambda handler, name, body, n: reset(handler)
        code = self.run_main()
        self.assertEqual(code, 2)
        self.assertEqual(self.server.calls["alpha.csv"], 2, "one retry, then the line")
        self.assertEqual(self.lines, ["contrast dataset failed: 127.0.0.1 could not be reached (the connection was "
                                      "reset), so the contest's data files were not downloaded: check this machine's "
                                      "internet connection or proxy, then run docker compose up -d --wait again. Or "
                                      "download the 3 files yourself from %s into data/dataset/, then run docker compose "
                                      "up -d --wait again." % TREE])
        self.assertNoLeftovers()

    def test_reset_while_connecting_once(self):
        real = fetch.http.client.HTTPConnection.connect
        calls = []

        def connect(conn):
            calls.append(conn.host)
            if len(calls) == 1:
                raise ConnectionResetError(104, "Connection reset by peer")
            return real(conn)
        with unittest.mock.patch.object(fetch.http.client.HTTPConnection, "connect", connect):
            self.assertEqual(self.run_main(), 0)
        self.assertEqual(self.server.calls["alpha.csv"], 1, "the reset connection sent nothing; the retry did")
        self.assertEqual(len(calls), 4, "one connection per file and one more for the retry")
        self.assertNoLeftovers(*FILES)

    def test_reset_mid_body_with_no_length(self):
        def cut(handler, name, body, n):
            handler.send_response(200)
            handler.end_headers()
            handler.wfile.write(body[: len(body) // 2])
            handler.wfile.flush()
            time.sleep(0.2)
            reset(handler)
        self.server.behaviour["alpha.csv"] = cut
        code = self.run_main()
        self.assertEqual(code, 5)
        self.assertTrue(self.lines[-1].startswith("contrast dataset failed: alpha.csv arrived incomplete (the connection "
                                                  "broke after "), self.lines[-1])
        self.assertIn("bytes), so it was not used: run docker compose up -d --wait again. Or download", self.lines[-1])
        self.assertNoLeftovers()

    def test_tls_context_verifies(self):
        context = fetch.tls_context()
        self.assertEqual(context.verify_mode, ssl.CERT_REQUIRED, "the server's certificate is checked")
        self.assertTrue(context.check_hostname, "and its host name")

    def test_https_uses_the_verifying_context(self):
        made, used = [], []
        real = fetch.tls_context

        def tls_context():
            made.append(real())
            return made[-1]

        class Connection:
            """Stands in for the TLS connection: records the context it is given and refuses, so nothing is sent."""

            def __init__(self, host, port=None, timeout=None, context=None):
                used.append(context)

            def connect(self):
                raise ConnectionRefusedError(111, "Connection refused")

            def close(self):
                pass
        with unittest.mock.patch.object(fetch, "tls_context", tls_context), \
                unittest.mock.patch.object(fetch.http.client, "HTTPSConnection", Connection):
            code = self.run_main(base="https://127.0.0.1:%d/x/" % closed_port())
        self.assertEqual(code, 2)
        self.assertEqual(len(made), 1, "an https address makes the verifying context once")
        self.assertEqual(len(used), 1)
        self.assertIs(used[0], made[0], "and the connection uses it")
        self.assertEqual(used[0].verify_mode, ssl.CERT_REQUIRED)
        self.assertTrue(used[0].check_hostname)

    def test_trickle_is_stalled_by_the_rate_floor(self):
        self.server.behaviour["alpha.csv"] = "trickle"
        started = time.monotonic()
        code = self.run_main(timeout=2)
        self.assertEqual(code, 5)
        self.assertLess(time.monotonic() - started, 6)
        self.assertTrue(self.lines[-1].startswith("contrast dataset failed: the download of alpha.csv stopped (under "
                                                  "1,024 bytes arrived in 2 s): run docker compose up -d --wait again. "
                                                  "Or download the 3 files yourself"), self.lines[-1])
        self.assertNoLeftovers()

    def test_run_deadline(self):
        self.server.behaviour["alpha.csv"] = "trickle"
        started = time.monotonic()
        code = self.run_main(timeout=30, deadline=1)
        self.assertEqual(code, 5)
        self.assertLess(time.monotonic() - started, 4)
        self.assertTrue(self.lines[-1].startswith("contrast dataset failed: the downloads took longer than the run's "
                                                  "limit and were stopped at alpha.csv: run docker compose up -d --wait "
                                                  "again."), self.lines[-1])
        self.assertNoLeftovers()

    def test_wrong_byte(self):
        self.server.behaviour["beta.csv"] = "wrong"
        code = self.run_main()
        self.assertEqual(code, 4)
        self.assertEqual(self.lines[-1], "contrast dataset failed: beta.csv was downloaded but its SHA-256 differs from "
                         "data/dataset/SHA256SUMS, so it was not used: run docker compose up -d --wait again; if this line "
                         "comes back, the file served is not the one this version of Contrast was tested with. Or download "
                         "the 3 files yourself from %s into data/dataset/, then run docker compose up -d --wait again."
                         % TREE)
        self.assertNoLeftovers("alpha.csv")

    def test_short_body(self):
        self.server.behaviour["alpha.csv"] = "short"
        code = self.run_main()
        self.assertEqual(code, 5)
        size = len(FILES["alpha.csv"])
        self.assertTrue(self.lines[-1].startswith("contrast dataset failed: alpha.csv arrived incomplete (%s of %s bytes), "
                                                  "so it was not used: run docker compose up -d --wait again. Or download"
                                                  % (format(size // 2, ","), format(size, ","))), self.lines[-1])
        self.assertNoLeftovers()

    def test_server_that_sends_nothing(self):
        self.server.behaviour["alpha.csv"] = "silent"
        started = time.monotonic()
        code = self.run_main(timeout=1)
        self.assertEqual(code, 5)
        self.assertLess(time.monotonic() - started, 2.5)
        self.assertTrue(self.lines[-1].startswith("contrast dataset failed: the download of alpha.csv stopped (nothing "
                                                  "arrived for 1 s): run docker compose up -d --wait again."), self.lines[-1])
        self.assertNoLeftovers()

    def test_closed_port(self):
        started = time.monotonic()
        code = self.run_main(base="http://127.0.0.1:%d/x/" % closed_port())
        self.assertEqual(code, 2)
        self.assertLess(time.monotonic() - started, 2)
        self.assertEqual(self.lines, ["contrast dataset failed: 127.0.0.1 could not be reached (the connection was "
                                      "refused), so the contest's data files were not downloaded: check this machine's "
                                      "internet connection or proxy, then run docker compose up -d --wait again. Or "
                                      "download the 3 files yourself from %s into data/dataset/, then run docker compose "
                                      "up -d --wait again." % TREE], "one line, no second file tried")
        self.assertNoLeftovers()

    def test_unresolved_name(self):
        code = self.run_main(base="http://contrast-no-such-host.invalid/x/")
        self.assertEqual(code, 2)
        self.assertTrue(self.lines[-1].startswith("contrast dataset failed: contrast-no-such-host.invalid could not be "
                                                  "reached (the name did not resolve)"), self.lines[-1])

    def test_redirect_off_github_not_followed(self):
        self.server.behaviour["alpha.csv"] = "away"
        code = self.run_main()
        self.assertEqual(code, 3)
        self.assertTrue(self.lines[-1].startswith("contrast dataset failed: 127.0.0.1 sent dataset/alpha.csv on to "
                                                  "another host (example.org), which is not followed"), self.lines[-1])
        self.assertNoLeftovers()

    def test_package_manager_route(self):
        self.server.behaviour["alpha.csv"] = "503"
        code = self.run_main("--route", "ipm", "--load", "bom")
        self.assertEqual(code, 3)
        where = os.path.abspath(self.folder)
        self.assertEqual(self.lines[-1], "contrast dataset failed: 127.0.0.1 answered HTTP 503 for dataset/alpha.csv: wait a "
                         "few minutes, then install again with -Dload=bom. Or download the 3 files yourself from %s into "
                         "%s/, then install again with -Dload=bom." % (TREE, where))

    def test_named_files_only(self):
        self.assertEqual(self.run_main("gamma.csv"), 0)
        self.assertEqual(self.server.requests, ["gamma.csv"])
        self.assertNoLeftovers("gamma.csv")

    def test_name_not_in_sums(self):
        self.assertEqual(self.run_main("delta.csv"), 6)
        self.assertEqual(self.lines, ["contrast dataset failed: data/dataset/SHA256SUMS has no line for delta.csv, so "
                                      "it cannot be checked: put SHA256SUMS back as the repository has it"])
        self.assertEqual(self.server.requests, [])

    def test_sums_missing(self):
        os.remove(os.path.join(self.folder, "SHA256SUMS"))
        self.assertEqual(self.run_main(), 6)
        self.assertEqual(self.lines, ["contrast dataset failed: data/dataset/SHA256SUMS could not be read (No such file "
                                      "or directory), so no download could be checked: put it back as the repository "
                                      "has it"])

    @unittest.skipIf(hasattr(os, "geteuid") and os.geteuid() == 0, "root writes to a folder whatever its mode")
    def test_folder_not_writable(self):
        os.chmod(self.folder, 0o555)
        try:
            code = self.run_main()
        finally:
            os.chmod(self.folder, 0o755)
        self.assertEqual(code, 6)
        self.assertTrue(self.lines[-1].startswith("contrast dataset failed: data/dataset cannot be written to (Permission "
                                                  "denied), so the contest's data files were not downloaded: make the "
                                                  "folder writable, then run docker compose up -d --wait again."), self.lines[-1])

    @unittest.skipIf(hasattr(os, "geteuid") and os.geteuid() == 0, "root writes to a folder whatever its mode")
    def test_folder_not_writable_on_the_other_routes(self):
        where = os.path.abspath(self.folder)
        for route in ("ipm", "hand"):
            self.lines.clear()
            os.chmod(self.folder, 0o555)
            try:
                code = self.run_main("--route", route)
            finally:
                os.chmod(self.folder, 0o755)
            self.assertEqual(code, 6)
            self.assertNotIn("docker", self.lines[-1])
            if route == "ipm":
                self.assertEqual(self.lines[-1], "contrast dataset failed: %s cannot be written to (Permission denied), "
                                 "so the contest's data files were not downloaded: give the copy to %s, or unpack it in "
                                 "a folder that user owns, then run the install again." % (where, fetch.user_name()))
            else:
                self.assertTrue(self.lines[-1].startswith(
                    "contrast dataset failed: data/dataset cannot be written to (Permission denied), so the contest's "
                    "data files were not downloaded: make the folder writable, then run python3 -I "
                    "python/contrast_dataset/fetch.py data/dataset again."), self.lines[-1])

    def test_user_name_is_the_name_of_the_user_this_run_writes_as(self):
        # The user id and the password database are stood in for, so the test asks nothing of the machine it runs on.
        try:
            import pwd
        except ImportError:
            self.skipTest("this system has no password database")
        entry = unittest.mock.Mock(pw_name="irisowner")
        with unittest.mock.patch.object(os, "geteuid", create=True, return_value=51773):
            with unittest.mock.patch.object(pwd, "getpwuid", return_value=entry) as asked:
                self.assertEqual(fetch.user_name(), "irisowner")
        asked.assert_called_once_with(51773)

    def test_user_name_of_a_user_with_no_name_is_its_number(self):
        # A container can run as a user id that the password database does not hold.
        try:
            import pwd
        except ImportError:
            self.skipTest("this system has no password database")
        unknown = KeyError("getpwuid(): uid not found: 99")
        with unittest.mock.patch.object(os, "geteuid", create=True, return_value=99):
            with unittest.mock.patch.object(pwd, "getpwuid", side_effect=unknown):
                self.assertEqual(fetch.user_name(), "uid 99")
                self.assertIn("give the copy to uid 99, or unpack it in a folder that user owns",
                              fetch.failure_line(fetch.cannot_write("x", PermissionError(13, "Permission denied")),
                                                 self.folder, 0, route="ipm"))

    def test_user_name_is_empty_where_there_is_no_user_id_to_ask(self):
        with unittest.mock.patch.object(os, "geteuid", create=True, side_effect=AttributeError("geteuid")):
            self.assertEqual(fetch.user_name(), "")

    def test_command_flushes_each_line(self):
        out = io.StringIO()
        real = sys.stdout
        sys.stdout = out
        try:
            code = fetch.main([self.folder], base=self.server.base, timeout=2)
        finally:
            sys.stdout = real
        self.assertEqual(code, 0)
        self.assertEqual(len(out.getvalue().splitlines()), 4)

    def test_stopped_by_the_outer_limit(self):
        self.assertEqual(self.run_main("--stopped-after", "600"), 5)
        self.assertEqual(self.server.requests, [])
        self.assertEqual(self.lines, ["contrast dataset failed: the download of the contest's data files was stopped after "
                                      "600 s: run docker compose up -d --wait again. Or download the 3 files yourself from "
                                      "%s into data/dataset/, then run docker compose up -d --wait again." % TREE])

    def test_pin(self):
        self.assertEqual(fetch.BASE, "https://raw.githubusercontent.com/isc-chlangle/sc-developer-contest-setup/"
                         "90f15b90705043aab2cd79092db925acc3604a62/dataset/")
        self.assertEqual(fetch.TREE, TREE)


class PackageTest(unittest.TestCase):
    """The package manager packs the module's folder as it finds it, so a package is built from a clean copy of the
    repository; this checks that such a copy holds no data file: git tracks none under data/dataset/ and ignores them."""

    ROOT = pathlib.Path(__file__).resolve().parent.parent.parent

    def git(self, *args):
        import shutil
        import subprocess
        if not (self.ROOT / ".git").exists() or not shutil.which("git"):
            self.skipTest("not a git checkout with git installed")
        return subprocess.run(["git", "-C", str(self.ROOT), *args], capture_output=True, text=True, check=False)

    def test_no_data_file_tracked(self):
        listed = self.git("ls-files", "data/dataset").stdout.split()
        self.assertEqual([n for n in listed if n.lower().endswith(".csv")], [])
        self.assertEqual(sorted(listed), ["data/dataset/LICENSE", "data/dataset/README.md", "data/dataset/SHA256SUMS"])

    def test_data_files_ignored(self):
        self.assertEqual(self.git("check-ignore", "-q", "data/dataset/salesOrders.csv").returncode, 0)

    def test_module_declares_the_data_folder(self):
        text = (self.ROOT / "module.xml").read_text(encoding="utf-8")
        self.assertIn('<Resource Name="/data/"/>', text)


if __name__ == "__main__":
    unittest.main()
