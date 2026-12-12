#!/usr/bin/env python3
"""Bound a simulator command and preserve its exact output, status and timing.

For CI's empty simulators only. Never pass credentials or health records here.
The caller must act on the returned exit status; a timeout is a failure (124).
"""
import argparse
import datetime
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import time


def run(command, directory, label, timeout):
    root = Path(directory)
    root.mkdir(parents=True, exist_ok=True)
    if not label or any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-_" for c in label):
        raise ValueError("Invalid diagnostic label")
    start = time.monotonic()
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    timed_out = False
    try:
        process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            output, _ = process.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            try:
                os.killpg(process.pid, signal.SIGTERM)
            except ProcessLookupError:
                pass
            try:
                output, _ = process.communicate(timeout=2)
            except subprocess.TimeoutExpired:
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                output, _ = process.communicate()
        code = 124 if timed_out else process.returncode
    except OSError as error:
        output = str(error).encode()
        code = 127
    (root / (label + ".log")).write_bytes(output)
    (root / (label + ".json")).write_text(json.dumps({
        "command": command, "startedAt": started, "elapsedSeconds": time.monotonic() - start,
        "exitStatus": code, "timedOut": timed_out, "timeoutSeconds": timeout,
    }, indent=2))
    sys.stdout.buffer.write(output)
    if timed_out:
        print(f"\nFAIL: {label} exceeded {timeout}s; command terminated", flush=True)
    return code if code >= 0 else 128 - code


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--directory", required=True)
    parser.add_argument("--label", required=True)
    parser.add_argument("--timeout", type=float, default=30)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command or args.timeout <= 0:
        parser.error("A command and positive timeout are required")
    sys.exit(run(command, args.directory, args.label, args.timeout))
