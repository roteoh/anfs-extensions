"""A CLI that signs in by URL, for sim's tests: offline, on 127.0.0.1 only.

  fake-cli login     loopback: listens on 127.0.0.1:$FAKE_PORT (0: any), asks for its sign-in
                     page to be opened ($BROWSER, or printed with FAKE_PRINT=1), and waits for the
                     browser's redirect to /?code=<FAKE_CODE>&state=<FAKE_STATE>; then signed in
  fake-cli paste     paste: prints its page and reads the code at the terminal
  fake-cli whoami    who is signed in: nothing when nobody

The page's host is FAKE_HOST (default accounts.example.test). FAKE_EXIT_AFTER_OPEN=1: it exits 3
once it asked for the page (a refused page leaves nothing to wait for). The state of the sign-in
is $FAKE_HOME/signed-in; what it was given, $FAKE_HOME/got.
"""
import http.server
import os
import subprocess
import sys
import urllib.parse

home = os.environ["FAKE_HOME"]
state = os.environ.get("FAKE_STATE", "st-123")
code = os.environ.get("FAKE_CODE", "C0DE-not-real")
host = os.environ.get("FAKE_HOST", "accounts.example.test")


def page(redirect):
    q = urllib.parse.urlencode({"client_id": "fake", "redirect_uri": redirect, "state": state,
                                "response_type": "code"})
    return f"https://{host}/o/auth?{q}"


def ask_open(url):
    if os.environ.get("FAKE_PRINT") == "1":
        print(f"Go to the following link in your browser:\n\n    {url}\n", flush=True)
        return
    browser = os.environ.get("BROWSER")
    if not browser or subprocess.call([browser, url]) != 0:
        print(f"Open this in a browser: {url}", flush=True)


def signed_in(how):
    with open(os.path.join(home, "signed-in"), "w") as f:
        f.write(how + "\n")


cmd = sys.argv[1] if len(sys.argv) > 1 else ""
if cmd == "whoami":
    if os.path.exists(os.path.join(home, "signed-in")):
        print("person@example.test")
    sys.exit(0)

if cmd == "paste":
    ask_open(page("urn:ietf:wg:oauth:2.0:oob"))
    got = input("Enter authorization code: ").strip()
    if got != code:
        print("wrong code", file=sys.stderr)
        sys.exit(2)
    signed_in("paste")
    sys.exit(0)

if cmd != "login":
    print("fake-cli: login, paste or whoami", file=sys.stderr)
    sys.exit(64)

result = {}


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        q = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
        result["code"] = q.get("code", [""])[0]
        result["state"] = q.get("state", [""])[0]
        ok = result["code"] == code and result["state"] == state
        self.send_response(200 if ok else 400)
        self.end_headers()
        self.wfile.write(b"signed in\n" if ok else b"no\n")

    def log_message(self, *args):
        pass


server = http.server.HTTPServer(("127.0.0.1", int(os.environ.get("FAKE_PORT", "0"))), Handler)
port = server.server_address[1]
ask_open(page(f"http://localhost:{port}/"))
if os.environ.get("FAKE_EXIT_AFTER_OPEN") == "1":
    sys.exit(3)
server.handle_request()
with open(os.path.join(home, "got"), "w") as f:
    f.write(f"args:{' '.join(sys.argv[2:])}\n")
if result.get("code") == code and result.get("state") == state:
    signed_in("loopback")
    sys.exit(0)
sys.exit(2)
