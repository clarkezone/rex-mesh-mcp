"""Exercise the installed-style HTTP entry point, with a Rex CLI fixture."""

import concurrent.futures
import http.client
import json
import os
import pathlib
import socket
import subprocess
import sys
import tempfile
import time
import unittest

BINARY = pathlib.Path(sys.argv.pop(1)).resolve()
SESSION = "session:12345678-1234-1234-1234-123456789abc"
BLOCK = "block:12345678-1234-1234-1234-123456789abc"

FIXTURE = """#!/usr/bin/env python3
import json, os, sys, time

argv = sys.argv[1:]
with open(os.environ['FIXTURE_CALLS'], 'a') as f:
    print(json.dumps(argv), file=f)
assert all(not key.startswith('REX_') for key in os.environ)
assert argv[:3] == ['--autostart=false', '--timeout=2s', '--color=never']
argv = argv[3:]
endpoint = None
if argv[0] == '-S':
    endpoint = argv[1]
    argv = argv[2:]
if argv[0] == 'send':
    assert endpoint in ('https://ready.example.invalid', 'https://uncertain.example.invalid')
    assert argv == ['send', '--submit', '-s', os.environ['FIXTURE_SESSION'], '-b', os.environ['FIXTURE_BLOCK']]
    with open(os.environ['FIXTURE_INPUT'], 'ab') as f:
        f.write(sys.stdin.buffer.read())
    sys.exit(1 if endpoint == 'https://uncertain.example.invalid' else 0)
assert argv[:2] == ['api', 'call'] and len(argv) == 4
method, args = argv[2], json.loads(argv[3])
if endpoint == 'https://missing.example.invalid':
    print('PRIVATE-UPSTREAM-ERROR', file=sys.stderr)
    sys.exit(1)
if endpoint == 'https://stall.example.invalid':
    time.sleep(20)
if endpoint == 'https://large.example.invalid':
    print('x' * 300000)
    sys.exit(0)
if endpoint == 'https://unexpected.example.invalid':
    print(json.dumps({'unexpected': 'not a session list'}))
    sys.exit(0)
if method == 'hosts.list':
    assert args == {} and endpoint is None
    print(json.dumps({'hosts': [
        {'label': 'ready', 'endpoints': ['https://ready.example.invalid']},
        {'label': 'missing', 'endpoints': ['https://missing.example.invalid']},
        {'label': 'fallback', 'endpoints': ['https://missing.example.invalid', 'https://ready.example.invalid']},
        {'label': 'stall', 'endpoints': ['https://stall.example.invalid']},
        {'label': 'large', 'endpoints': ['https://large.example.invalid']},
        {'label': 'uncertain', 'endpoints': ['https://uncertain.example.invalid', 'https://ready.example.invalid']},
        {'label': 'exited', 'endpoints': ['https://exited.example.invalid']},
        {'label': '@local', 'endpoints': ['https://remote-local.example.invalid']},
        {'label': 'unexpected', 'endpoints': ['https://unexpected.example.invalid']},
        {'label': 'ssh-only', 'endpoints': ['ssh://unsupported.example.invalid']},
    ]}))
elif method == 'session.list':
    assert args == {}
    print(json.dumps({'sessions': [{'session_id': os.environ['FIXTURE_SESSION'], 'label': 'Demo'}]}))
elif method == 'session.view':
    assert args == {'session_id': os.environ['FIXTURE_SESSION']}
    print(json.dumps({'session_id': args['session_id'], 'windows': []}))
elif method in ('com.superlogical.terminal.format', 'com.superlogical.terminal.process'):
    assert args['session_id'] == os.environ['FIXTURE_SESSION']
    assert args['block_id'] == os.environ['FIXTURE_BLOCK']
    if method.endswith('.format'):
        assert args['args'] == {'format': 'text', 'trim': True, 'max_bytes': 32768}
        print(json.dumps({'content': 'TERMINAL-CANARY λ', 'id': 12, 'eof': False}))
    else:
        assert args['args'] == {}
        last_exit = {'exit_code': 0} if endpoint == 'https://exited.example.invalid' else None
        print(json.dumps({'foreground': {'name': 'demo'}, 'last_exit': last_exit}))
else:
    raise RuntimeError('unexpected forwarded method')
"""


class GatewayTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = pathlib.Path(self.tmp.name)
        fixture = root / "Rex App" / "rex"
        fixture.parent.mkdir()
        fixture.write_text(FIXTURE)
        fixture.chmod(0o755)
        self.calls = root / "calls.jsonl"
        self.calls.touch()
        self.sent = root / "sent.txt"
        self.sent.touch()
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            self.port = sock.getsockname()[1]
        environment = dict(os.environ, FIXTURE_CALLS=str(self.calls), FIXTURE_SESSION=SESSION,
                           FIXTURE_BLOCK=BLOCK, FIXTURE_INPUT=str(self.sent), REX_SERVER="https://wrong.example.invalid")
        input_options = ["--allow-pane-input"] if self._testMethodName == "test_opt_in_sends_once_to_existing_pane" else []
        self.server = subprocess.Popen(
            [BINARY, "--port", str(self.port), "--rex", fixture, "--host", f"gateway.example:{self.port}",
             "--origin", "https://app.example", *input_options], env=environment, stderr=subprocess.PIPE,
        )
        self.addCleanup(self.stop_server)
        for _ in range(100):
            if self.server.poll() is not None:
                self.fail(self.server.stderr.read().decode())
            try:
                if self.request("GET", "/healthz")[0] == 200:
                    break
            except ConnectionRefusedError:
                time.sleep(0.02)
        else:
            self.fail("gateway did not become ready")

    def stop_server(self):
        if self.server.poll() is None:
            self.server.terminate()
        try:
            _, logs = self.server.communicate(timeout=4)
        except subprocess.TimeoutExpired:
            self.server.kill()
            self.server.communicate()
            raise
        self.assertEqual(self.server.returncode, 0, logs.decode())
        for canary in (b"TERMINAL-CANARY", b"PRIVATE-UPSTREAM-ERROR", b"wrong.example.invalid", b"INPUT-CANARY"):
            self.assertNotIn(canary, logs)

    def request(self, method, path, body=None, headers=None):
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        try:
            connection.request(method, path, body=body, headers=headers or {})
            response = connection.getresponse()
            return response.status, response.read()
        finally:
            connection.close()

    def rpc(self, method, params=None, notification=False):
        request = {"jsonrpc": "2.0", "method": method}
        if not notification:
            request["id"] = 1
        if params is not None:
            request["params"] = params
        status, body = self.request("POST", "/mcp", json.dumps(request), {
            "Content-Type": "application/json", "Accept": "application/json, text/event-stream",
            "MCP-Protocol-Version": "2025-11-25",
        })
        self.assertEqual(status, 202 if notification else 200, body)
        return json.loads(body) if body else None

    def call(self, name, **arguments):
        return self.rpc("tools/call", {"name": name, "arguments": arguments})

    def test_discovery_and_read_only_calls(self):
        initialized = self.rpc("initialize", {"protocolVersion": "2025-11-25", "capabilities": {},
                                              "clientInfo": {"name": "fixture", "version": "1"}})
        self.assertEqual(initialized["result"]["protocolVersion"], "2025-11-25")
        self.assertEqual(initialized["result"]["capabilities"]["tools"], {})
        self.assertEqual(self.rpc("ping")["result"], {})
        self.assertIsNone(self.rpc("notifications/initialized", notification=True))
        tools = self.rpc("tools/list")["result"]["tools"]
        self.assertEqual(len(tools), 5)
        self.assertTrue(all(tool["annotations"]["readOnlyHint"] for tool in tools))
        self.assertEqual(tools[0]["inputSchema"]["properties"], {})
        self.assertIn("error", self.call("server.stop"))
        self.assertIn("error", self.call("send_message", host="@local", session_id=SESSION,
                                         block_id=BLOCK, message="INPUT-CANARY"))
        self.assertIn("error", self.call("list_sessions", host="ready", method="server.stop"))
        self.assertIn("error", self.call("inspect_session", host="@local", session_id="short"))
        self.assertEqual(self.calls.read_text(), "")

        inventory = self.call("list_hosts")["result"]["structuredContent"]["hosts"]
        statuses = {row["host"]: row["status"] for row in inventory}
        self.assertEqual(statuses["ssh-only"], "unsupported")
        self.assertEqual(statuses["@local"], "available")
        self.assertEqual(statuses["@@local"], "configured")
        for host in ("missing", "ssh-only", "https://caller.example.invalid", "large", "unexpected"):
            self.assertTrue(self.call("list_sessions", host=host)["result"]["isError"])
        self.assertIn("structuredContent", self.call("list_sessions", host="@@local")["result"])
        result = self.call("list_sessions", host="ready")["result"]["structuredContent"]
        self.assertEqual(result["rex"]["sessions"][0]["session_id"], SESSION)
        self.assertEqual(self.call("inspect_session", host="@local", session_id=SESSION)
                         ["result"]["structuredContent"]["rex"]["session_id"], SESSION)
        capture = self.call("capture_pane", host="ready", session_id=SESSION, block_id=BLOCK)
        payload = capture["result"]["structuredContent"]
        self.assertEqual(payload["text"], "TERMINAL-CANARY λ")
        self.assertTrue(payload["truncated"])
        self.assertGreater(payload["captured_at_unix_ms"], 0)
        process = self.call("pane_process", host="@local", session_id=SESSION, block_id=BLOCK)
        self.assertEqual(process["result"]["structuredContent"]["rex"]["foreground"]["name"], "demo")
        calls = [json.loads(line) for line in self.calls.read_text().splitlines()]
        self.assertNotIn("ssh://unsupported.example.invalid", [arg for call in calls for arg in call])
        self.assertTrue(any("https://remote-local.example.invalid" in argv and "session.list" in argv for argv in calls))
        self.assertTrue(all("--autostart=false" in argv for argv in calls))
        self.assertEqual(sum("session.list" in argv and "-S" not in argv for argv in calls), 0)

    def test_header_and_body_checks(self):
        self.assertEqual(self.request("GET", "/mcp")[0], 405)
        self.assertEqual(self.request("GET", "/healthz", headers={"Host": "evil.example"})[0], 403)
        self.assertEqual(self.request("GET", "/healthz", headers={"Origin": "https://evil.example"})[0], 403)
        self.assertEqual(self.request("GET", "/healthz", headers={
            "Host": f"gateway.example:{self.port}", "Origin": "https://app.example",
        })[0], 200)
        self.assertEqual(self.request("POST", "/mcp", "{}",
                                      {"MCP-Protocol-Version": "bogus"})[0], 400)
        self.assertEqual(self.request("POST", "/mcp", b"x" * 16385,
                                      {"Content-Type": "application/json"})[0], 413)
        self.assertEqual(self.calls.read_text(), "")

    def test_stalled_host_does_not_block_a_reachable_host(self):
        with concurrent.futures.ThreadPoolExecutor() as executor:
            stalled = executor.submit(self.call, "list_sessions", host="stall")
            deadline = time.monotonic() + 2
            while "stall.example.invalid" not in self.calls.read_text():
                self.assertLess(time.monotonic(), deadline)
                time.sleep(0.02)
            reachable = self.call("list_sessions", host="ready")
            self.assertIn("structuredContent", reachable["result"])
            self.assertFalse(stalled.done())
            result = stalled.result(timeout=6)
            self.assertTrue(result["result"]["isError"])
            self.assertIn("timed out", result["result"]["content"][0]["text"])

    def test_opt_in_sends_once_to_existing_pane(self):
        tools = self.rpc("tools/list")["result"]["tools"]
        self.assertEqual(tools[-1]["name"], "send_message")
        self.assertFalse(tools[-1]["annotations"]["readOnlyHint"])

        def send(host, message):
            return self.call("send_message", host=host, session_id=SESSION, block_id=BLOCK, message=message)

        self.assertIn("error", send("ready", "first\nsecond"))
        self.assertIn("error", send("ready", "control\x1b"))
        self.assertTrue(send("exited", "INPUT-CANARY")["result"]["isError"])
        self.assertEqual(self.sent.read_text(), "")

        message = "INPUT-CANARY λ"
        result = send("ready", message)["result"]["structuredContent"]
        self.assertEqual(result, {"status": "input_sent", "host": "ready",
                                  "session_id": SESSION, "block_id": BLOCK})
        self.assertEqual(self.sent.read_bytes(), message.encode())

        reply = send("fallback", message)["result"]
        self.assertFalse(reply.get("isError"), reply)
        self.assertEqual(reply["structuredContent"], {
            "status": "input_sent", "host": "fallback", "session_id": SESSION, "block_id": BLOCK,
        })
        self.assertEqual(self.sent.read_bytes(), message.encode() * 2)

        result = send("uncertain", message)["result"]
        self.assertTrue(result["isError"])
        self.assertIn("outcome unknown", result["content"][0]["text"])
        self.assertEqual(self.sent.read_bytes(), message.encode() * 3)

        calls = [json.loads(line) for line in self.calls.read_text().splitlines()]
        writes = [(argv[4], argv[5:7]) for argv in calls if len(argv) >= 6 and argv[5] in ("send", "send-key")]
        self.assertEqual(writes, [
            ("https://ready.example.invalid", ["send", "--submit"]),
            ("https://ready.example.invalid", ["send", "--submit"]),
            ("https://uncertain.example.invalid", ["send", "--submit"]),
        ])
        self.assertTrue(all(message not in argv for argv in calls))


if __name__ == "__main__":
    unittest.main()
