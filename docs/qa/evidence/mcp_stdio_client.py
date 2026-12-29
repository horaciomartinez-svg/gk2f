#!/usr/bin/env python3
"""Small, dependency-free MCP stdio client used for the GK2F R0 smoke test.

Usage:
  python mcp_stdio_client.py list <output.json>
  python mcp_stdio_client.py call <tool-name> <arguments.json> <output.json>
"""
import json
import os
import queue
import subprocess
import sys
import threading
import time


class McpStdioClient:
    def __init__(self, command, args, cwd=None, timeout=90):
        self.timeout = timeout
        self.proc = subprocess.Popen(
            [command, *args],
            cwd=cwd,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            bufsize=1,
        )
        self.inbox = queue.Queue()
        self.stderr_lines = []
        self.next_id = 1
        threading.Thread(target=self._read_stdout, daemon=True).start()
        threading.Thread(target=self._read_stderr, daemon=True).start()

    def _read_stdout(self):
        for line in self.proc.stdout:
            self.inbox.put(line)

    def _read_stderr(self):
        for line in self.proc.stderr:
            self.stderr_lines.append(line.rstrip("\r\n"))

    def _send(self, obj):
        self.proc.stdin.write(json.dumps(obj, ensure_ascii=False) + "\n")
        self.proc.stdin.flush()

    def request(self, method, params=None):
        request_id = self.next_id
        self.next_id += 1
        message = {"jsonrpc": "2.0", "id": request_id, "method": method}
        if params is not None:
            message["params"] = params
        self._send(message)
        deadline = time.monotonic() + self.timeout
        while time.monotonic() < deadline:
            remaining = max(0.05, deadline - time.monotonic())
            try:
                line = self.inbox.get(timeout=remaining)
            except queue.Empty:
                break
            try:
                response = json.loads(line)
            except json.JSONDecodeError:
                continue
            if response.get("id") == request_id:
                return response
        raise TimeoutError(
            "No response to %s within %ss; stderr=%r"
            % (method, self.timeout, "\n".join(self.stderr_lines[-20:]))
        )

    def notify(self, method, params=None):
        message = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            message["params"] = params
        self._send(message)

    def initialize(self):
        response = self.request(
            "initialize",
            {
                "protocolVersion": "2025-06-18",
                "capabilities": {},
                "clientInfo": {"name": "dsh-r0-smoke", "version": "1.0.0"},
            },
        )
        self.notify("notifications/initialized", {})
        return response

    def close(self):
        try:
            if self.proc.stdin:
                self.proc.stdin.close()
        except OSError:
            pass
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.proc.kill()


def main(argv):
    if len(argv) < 3 or argv[1] not in ("list", "call"):
        print(__doc__, file=sys.stderr)
        return 2
    omg = os.path.join(os.environ["LOCALAPPDATA"], "omg", "bin", "omg.exe")
    client = McpStdioClient(omg, ["mcp"], cwd=os.getcwd())
    transcript = {"server": {"command": omg, "args": ["mcp"]}, "clientInfo": {"name": "dsh-r0-smoke", "version": "1.0.0"}}
    try:
        transcript["initialize"] = client.initialize()
        if argv[1] == "list":
            transcript["tools/list"] = client.request("tools/list", {})
            output = argv[2]
            result = transcript["tools/list"].get("result", {})
            tools = result.get("tools", [])
            print("tools=%d nextCursor=%r" % (len(tools), result.get("nextCursor")))
            for tool in tools:
                print("-", tool.get("name"), "::", (tool.get("description") or "").splitlines()[0][:180])
        else:
            tool_name, output = argv[2], argv[4]
            raw_arguments = argv[3]
            if raw_arguments.startswith("@"):
                with open(raw_arguments[1:], "r", encoding="utf-8") as handle:
                    arguments = json.load(handle)
            else:
                arguments = json.loads(raw_arguments)
            transcript["tools/call"] = {
                "request": {"name": tool_name, "arguments": arguments},
                "response": client.request(
                    "tools/call", {"name": tool_name, "arguments": arguments}
                ),
            }
            print(json.dumps(transcript["tools/call"]["response"], ensure_ascii=False, indent=2))
        with open(output, "w", encoding="utf-8", newline="\n") as handle:
            json.dump(transcript, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
        return 0
    finally:
        client.close()


if __name__ == "__main__":
    sys.exit(main(sys.argv))
