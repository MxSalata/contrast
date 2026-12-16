"""Downloads the contest's data files into a folder and checks each against the folder's SHA256SUMS.

    python3 -I python/contrast_dataset/fetch.py FOLDER [NAME ...] [--route docker|ipm|hand] [--load MODE]

FOLDER holds SHA256SUMS, which lists the files and their SHA-256. With no NAME every file it lists is fetched. A file
already in the folder whose SHA-256 matches is kept and nothing is requested for it; any other is downloaded from the
organisers' setup repository at one fixed commit, written to a temporary file beside it, and renamed into place only
when its length and SHA-256 match. Standard library only, so the image's own interpreter, a developer's Python 3 and
the package manager's install all run the same code.

Each file gets one line and the run one closing line, flushed as written. Every failure is one line that starts with
"contrast dataset failed:", names the file and the host, and says what to do; the route decides which command that
line repeats (the image build's by default, the package manager's install with --route ipm, this command with
--route hand), so only the image build's lines name a Docker Compose command. A folder that cannot be written to is
named with what to do about it on that route: with --route ipm, the user the copy must belong to. Exit 0 when every file is in place; 2 the host could not be reached, 3 it did not serve a file, 4 a
SHA-256 differs, 5 a download arrived incomplete, stalled or ran out of time, 6 the folder cannot be read or written.
With --stopped-after SECONDS nothing is downloaded: it prints the line of a run that an outer limit (the build's
timeout) stopped, so that line is written in one place.
"""

import argparse
import hashlib
import http.client
import os
import socket
import ssl
import sys
import tempfile
import time
import urllib.parse

REPOSITORY = "isc-chlangle/sc-developer-contest-setup"
COMMIT = "90f15b90705043aab2cd79092db925acc3604a62"
HOST = "raw.githubusercontent.com"
BASE = "https://" + HOST + "/" + REPOSITORY + "/" + COMMIT + "/dataset/"
TREE = "https://github.com/" + REPOSITORY + "/tree/" + COMMIT + "/dataset"
SUMS = "SHA256SUMS"

# A file larger than this is not one of the contest's (the largest is 1.2 MB), so no more of it is read.
MAX_BYTES = 2 * 1024 * 1024
# A read that waits this long for a byte, or a window of this many seconds that brings fewer than FLOOR_BYTES, stalls.
TIMEOUT = 20
FLOOR_BYTES = 1024
# The whole run stops after this many seconds, checked between reads; the build's outer limit is 600 s.
DEADLINE = 540
# Redirects are followed only to these hosts, and to the host of the base address itself.
GITHUB_HOSTS = ("github.com", "raw.githubusercontent.com", "objects.githubusercontent.com")
CHUNK = 64 * 1024

UNREACHABLE, NOT_SERVED, CHECKSUM, INCOMPLETE, LOCAL = 2, 3, 4, 5, 6


class FetchError(Exception):
    """One failure: the exit code and the sentence after "contrast dataset failed: ", up to the route's ending."""

    def __init__(self, code, sentence, tail=True):
        super().__init__(sentence)
        self.code = code
        self.sentence = sentence
        self.tail = tail


class Retry(Exception):
    """A reset connection or a server error: worth one more try of the same file."""

    def __init__(self, error):
        super().__init__(error.sentence)
        self.error = error


def label(folder):
    """How a line names the folder: data/dataset when it is the repository's folder, else its path."""
    path = os.path.normpath(os.path.abspath(folder)).replace(os.sep, "/")
    return "data/dataset" if path.endswith("/data/dataset") else path


def read_sums(folder):
    """The SHA-256 of each file by name, in the order SHA256SUMS lists them."""
    path = os.path.join(folder, SUMS)
    try:
        with open(path, "r", encoding="utf-8") as f:
            text = f.read()
    except OSError as e:
        raise FetchError(LOCAL, "%s/%s could not be read (%s), so no download could be checked: put it back as "
                         "the repository has it" % (label(folder), SUMS, e.strerror or e), tail=False)
    sums = {}
    for line in text.splitlines():
        parts = line.split()
        if len(parts) == 2:
            sums[parts[1].lstrip("*")] = parts[0].lower()
    return sums


def sha256_of(path):
    """The SHA-256 of a file, or None when there is no such file."""
    h = hashlib.sha256()
    try:
        with open(path, "rb") as f:
            for block in iter(lambda: f.read(CHUNK), b""):
                h.update(block)
    except FileNotFoundError:
        return None
    return h.hexdigest()


def tls_context():
    """Verifies the server's certificate and host name. When the interpreter knows no certificate store, the
    system's own file is used, from the places the common systems keep it."""
    context = ssl.create_default_context()
    if not context.get_ca_certs():
        paths = ssl.get_default_verify_paths()
        if not (paths.cafile and os.path.isfile(paths.cafile)) and not (paths.capath and os.path.isdir(paths.capath)):
            for candidate in ("/etc/ssl/certs/ca-certificates.crt", "/etc/pki/tls/certs/ca-bundle.crt",
                              "/etc/ssl/cert.pem", "/usr/local/etc/openssl/cert.pem"):
                if os.path.isfile(candidate):
                    context.load_verify_locations(cafile=candidate)
                    break
    return context


def why_unreachable(error, timeout):
    """The words in brackets of the unreachable line, for a failure to connect."""
    if isinstance(error, ssl.SSLCertVerificationError):
        return "its certificate was not trusted"
    if isinstance(error, socket.gaierror):
        return "the name did not resolve"
    if isinstance(error, ConnectionRefusedError):
        return "the connection was refused"
    if isinstance(error, (socket.timeout, TimeoutError)):
        return "no answer in %d s" % timeout
    if isinstance(error, ConnectionResetError):
        return "the connection was reset"
    return "%s" % (getattr(error, "strerror", None) or error.__class__.__name__)


def unreachable(host, error, timeout):
    return FetchError(UNREACHABLE, "%s could not be reached (%s), so the contest's data files were not downloaded: "
                      "check this machine's internet connection or proxy, then {again}." % (host, why_unreachable(error, timeout)))


class Download:
    """One file's download from the base address into the folder, bounded by the timeouts and the run's deadline."""

    def __init__(self, base, folder, name, expected, ends, timeout, floor_bytes, context):
        self.base, self.folder, self.name, self.expected = base, folder, name, expected
        self.ends, self.timeout, self.floor_bytes, self.context = ends, timeout, floor_bytes, context
        self.allowed = set(GITHUB_HOSTS) | {urllib.parse.urlsplit(base).hostname}

    def overdue(self):
        if time.monotonic() > self.ends:
            raise FetchError(INCOMPLETE, "the downloads took longer than the run's limit and were stopped at %s: "
                             "{again}." % self.name)

    def connect(self, url):
        parts = urllib.parse.urlsplit(url)
        port = parts.port
        if parts.scheme == "https":
            conn = http.client.HTTPSConnection(parts.hostname, port, timeout=self.timeout, context=self.context)
        else:
            conn = http.client.HTTPConnection(parts.hostname, port, timeout=self.timeout)
        path = parts.path + ("?" + parts.query if parts.query else "")
        try:
            conn.connect()
        except ConnectionResetError as e:
            conn.close()
            raise Retry(unreachable(parts.hostname, e, self.timeout))
        except (OSError, ssl.SSLError) as e:
            conn.close()
            raise unreachable(parts.hostname, e, self.timeout)
        return conn, parts.hostname, path

    def response(self):
        """The open response for the file, after at most three redirects within GitHub's hosts."""
        url = self.base + self.name
        for _ in range(4):
            conn, host, path = self.connect(url)
            try:
                conn.request("GET", path, headers={"User-Agent": "contrast-dataset-fetch", "Accept-Encoding": "identity"})
                resp = conn.getresponse()
            except (socket.timeout, TimeoutError):
                conn.close()
                raise FetchError(INCOMPLETE, "the download of %s stopped (nothing arrived for %d s): {again}."
                                 % (self.name, self.timeout))
            except (ConnectionResetError, BrokenPipeError):
                conn.close()
                raise Retry(unreachable(host, ConnectionResetError(), self.timeout))
            except (OSError, http.client.HTTPException) as e:
                conn.close()
                raise unreachable(host, e, self.timeout)
            if resp.status in (301, 302, 303, 307, 308):
                target = urllib.parse.urljoin(url, resp.getheader("Location") or "")
                conn.close()
                if urllib.parse.urlsplit(target).hostname not in self.allowed:
                    raise FetchError(NOT_SERVED, "%s sent dataset/%s on to another host (%s), which is not followed: "
                                     "{again}." % (host, self.name, urllib.parse.urlsplit(target).hostname))
                url = target
                continue
            if resp.status == 404:
                conn.close()
                raise FetchError(NOT_SERVED, "the contest's setup repository does not serve dataset/%s at commit %s "
                                 "(HTTP 404), so {stopped}: the files may have moved; put the %s files in "
                                 "{folder}/ ({folder}/%s lists them), then {again}." % (self.name, COMMIT[:7], "{count}", SUMS),
                                 tail=False)
            if resp.status != 200:
                conn.close()
                error = FetchError(NOT_SERVED, "%s answered HTTP %d for dataset/%s: wait a few minutes, then {again}."
                                   % (host, resp.status, self.name))
                if resp.status >= 500:
                    raise Retry(error)
                raise error
            return conn, resp
        raise FetchError(NOT_SERVED, "%s redirected dataset/%s too many times: {again}." % (HOST, self.name))

    def run(self):
        """Downloads the file and renames it into place; returns its length. Raises FetchError or Retry."""
        self.overdue()
        conn, resp = self.response()
        try:
            length = resp.getheader("Content-Length")
            length = int(length) if length and length.isdigit() else None
            try:
                fd, temp = tempfile.mkstemp(prefix="." + self.name + ".", suffix=".part", dir=self.folder)
            except OSError as e:
                raise cannot_write(self.folder, e)
            try:
                received, broken = self.stream(resp, fd)
                if length is not None and received < length:
                    raise FetchError(INCOMPLETE, "%s arrived incomplete (%s of %s bytes), so it was not used: {again}."
                                     % (self.name, format(received, ","), format(length, ",")))
                # With no length announced, only the broken read shows that the file was cut short.
                if broken and length is None:
                    raise FetchError(INCOMPLETE, "%s arrived incomplete (the connection broke after %s bytes), so it "
                                     "was not used: {again}." % (self.name, format(received, ",")))
                if received > MAX_BYTES or sha256_of(temp) != self.expected:
                    raise FetchError(CHECKSUM, "%s was downloaded but its SHA-256 differs from {folder}/%s, so it was "
                                     "not used: {again}; if this line comes back, the file served is not the one this "
                                     "version of Contrast was tested with." % (self.name, SUMS))
                try:
                    os.chmod(temp, 0o644)
                    os.replace(temp, os.path.join(self.folder, self.name))
                except OSError as e:
                    raise cannot_write(self.folder, e)
                temp = None
                return received
            finally:
                if temp is not None:
                    try:
                        os.unlink(temp)
                    except OSError:
                        pass
        finally:
            resp.close()
            conn.close()

    def stream(self, resp, fd):
        """Writes the body to fd; a read that waits TIMEOUT s, or a window of TIMEOUT s with under FLOOR_BYTES, stalls.
        Returns the bytes received and whether the connection broke before the body ended."""
        received, broken = 0, False
        window_start, window_bytes = time.monotonic(), 0
        with os.fdopen(fd, "wb") as out:
            while received <= MAX_BYTES:
                self.overdue()
                try:
                    block = resp.read1(CHUNK)
                except (socket.timeout, TimeoutError):
                    raise FetchError(INCOMPLETE, "the download of %s stopped (nothing arrived for %d s): {again}."
                                     % (self.name, self.timeout))
                except (ConnectionResetError, http.client.IncompleteRead, http.client.HTTPException, OSError):
                    broken = True
                    break
                if not block:
                    break
                try:
                    out.write(block)
                except OSError as e:
                    raise cannot_write(self.folder, e)
                received += len(block)
                window_bytes += len(block)
                now = time.monotonic()
                if now - window_start >= self.timeout:
                    if window_bytes < self.floor_bytes:
                        raise FetchError(INCOMPLETE, "the download of %s stopped (under %s bytes arrived in %d s): "
                                         "{again}." % (self.name, format(self.floor_bytes, ","), self.timeout))
                    window_start, window_bytes = now, 0
        return received, broken


def cannot_write(folder, error):
    """The folder cannot be written to: what to do depends on the route, so failure_line words it ({writable})."""
    return FetchError(LOCAL, "{folder} cannot be written to (%s), so the contest's data files were not downloaded: "
                      "{writable}." % (getattr(error, "strerror", None) or error))


def user_name():
    """The name of the user this run writes as, "uid N" when that user has no name, "" where there is none to ask."""
    try:
        import pwd
        uid = os.geteuid()
    except (ImportError, AttributeError):
        return ""
    try:
        return pwd.getpwuid(uid).pw_name
    except KeyError:
        return "uid %d" % uid


def fetch(folder, names=None, deadline=DEADLINE, base=BASE, timeout=TIMEOUT, floor_bytes=FLOOR_BYTES, say=print):
    """Puts each named file (every file SHA256SUMS lists when names is empty) in folder, checked against SHA256SUMS.
    say receives each line as it is written. Returns the number of files downloaded; raises FetchError."""
    sums = read_sums(folder)
    names = list(names) if names else list(sums)
    where = label(folder)
    for name in names:
        if name not in sums:
            raise FetchError(LOCAL, "%s/%s has no line for %s, so it cannot be checked: put %s back as the repository "
                             "has it" % (where, SUMS, name, SUMS), tail=False)
    ends = time.monotonic() + deadline
    context = tls_context() if base.startswith("https:") else None
    downloaded = 0
    for name in names:
        have = sha256_of(os.path.join(folder, name))
        if have == sums[name]:
            say("contrast dataset: %s already in %s, SHA-256 matches" % (name, where))
            continue
        if have is not None:
            say("contrast dataset: %s/%s differs from %s/%s, so it was downloaded instead" % (where, name, where, SUMS))
        job = Download(base, folder, name, sums[name], ends, timeout, floor_bytes, context)
        try:
            size = job.run()
        except Retry as first:
            try:
                size = job.run()
            except Retry as second:
                raise second.error
        say("contrast dataset: %s downloaded, %s bytes, SHA-256 matches" % (name, format(size, ",")))
        downloaded += 1
    if downloaded:
        say("contrast dataset: the contest's %d data files are in place, from github.com/%s at commit %s, each checked "
            "against %s/%s" % (len(names), REPOSITORY, COMMIT[:7], where, SUMS))
    else:
        say("contrast dataset: the %d files in %s match %s/%s, so nothing was downloaded" % (len(names), where, where, SUMS))
    return downloaded


AGAIN = {
    "docker": "run docker compose up -d --wait again",
    "hand": "run python3 -I python/contrast_dataset/fetch.py data/dataset again",
}
STOPPED = {"docker": "the build stopped", "hand": "the download stopped"}


def failure_line(error, folder, count, route="docker", load="1"):
    """The one line a failure prints: its sentence with the route's command, then the by-hand route."""
    if route == "ipm":
        where = os.path.normpath(os.path.abspath(folder)).replace(os.sep, "/")
        again, stopped = "install again with -Dload=%s" % load, "the install stopped"
    else:
        where = label(folder)
        again, stopped = AGAIN.get(route, AGAIN["docker"]), STOPPED.get(route, STOPPED["docker"])
    into = where if route == "ipm" else "data/dataset"
    # A folder that cannot be written to: on the package manager's route the copy belongs to another user than the
    # instance's, and the same install again changes nothing, so the line names that user and the two ways on.
    if route == "ipm":
        writable = ("give the copy to %s, or unpack it in a folder that user owns, then run the install again"
                    % (user_name() or "the instance's user"))
    else:
        writable = "make the folder writable, then " + again
    text = error.sentence.replace("{writable}", writable)
    text = text.replace("{again}", again).replace("{folder}", where).replace("{count}", str(count))
    text = text.replace("{stopped}", stopped)
    if error.tail and not (route == "ipm" and error.code == LOCAL):
        text += " Or download the %d files yourself from %s into %s/, then %s." % (count, TREE, into, again)
    return "contrast dataset failed: " + text


def main(argv=None, **options):
    """The command: prints the lines and returns the exit code. options go to fetch (the tests' base and timeouts)."""
    parser = argparse.ArgumentParser(prog="fetch.py", description="Downloads the contest's data files and checks them.")
    parser.add_argument("folder", help="the folder that holds SHA256SUMS (data/dataset)")
    parser.add_argument("names", nargs="*", help="the files to fetch (default: every file SHA256SUMS lists)")
    parser.add_argument("--route", choices=("docker", "ipm", "hand"), default="docker",
                        help="which command a failure line repeats (default: the image build's)")
    parser.add_argument("--load", default="1", help="with --route ipm, the -Dload value a failure line repeats")
    parser.add_argument("--stopped-after", type=int, metavar="SECONDS",
                        help="download nothing; print the line of a run that an outer limit stopped after SECONDS")
    args = parser.parse_args(argv)
    say = options.pop("say", None) or (lambda line: print(line, flush=True))
    count = len(args.names)
    try:
        if not count:
            count = len(read_sums(args.folder))
        if args.stopped_after is not None:
            raise FetchError(INCOMPLETE, "the download of the contest's data files was stopped after %d s: {again}."
                             % args.stopped_after)
        fetch(args.folder, args.names, say=say, **options)
    except FetchError as error:
        say(failure_line(error, args.folder, count or 17, args.route, args.load))
        return error.code
    return 0


if __name__ == "__main__":
    sys.exit(main())
