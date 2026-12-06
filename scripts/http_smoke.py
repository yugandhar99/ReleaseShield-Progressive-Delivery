"""Real HTTP smoke check, robust to an occupied fixed port.

Starts our actual Uvicorn server on an OS-selected available port, checks
readiness, a synthetic checkout, and Prometheus metrics, and terminates it.
"""
from __future__ import annotations

import json
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request
from pathlib import Path


HOST = "127.0.0.1"


def choose_free_port() -> int:
    """Ask the OS for an available TCP port; don't assume 18080 is unused."""
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.bind((HOST, 0))
        return int(sock.getsockname()[1])


def smoke_test() -> None:
    port = choose_free_port()
    base = f"http://{HOST}:{port}"
    root = Path(__file__).resolve().parents[1]

    with tempfile.TemporaryFile(mode="w+t", encoding="utf-8") as log:
        proc = subprocess.Popen(
            [sys.executable, "-m", "uvicorn", "app.main:app", "--host", HOST, "--port", str(port)],
            cwd=root,
            stdout=log,
            stderr=subprocess.STDOUT,
        )
        try:
            for _ in range(60):
                if proc.poll() is not None:
                    raise RuntimeError(f"Uvicorn exited early ({proc.returncode})")
                try:
                    with urllib.request.urlopen(base + "/health/ready", timeout=1) as response:
                        payload = json.load(response)
                        if response.status == 200 and payload.get("status") == "ready":
                            break
                except (OSError, ValueError):
                    time.sleep(0.25)
            else:
                raise RuntimeError("HTTP smoke server did not become ready")

            print("PASS: /health/ready")
            checkout = {
                "cart_id": "phase1_smoke",
                "items": [{"sku": "LAB_BOOK", "quantity": 2, "unit_price_cents": 1250}],
            }
            request = urllib.request.Request(
                base + "/api/v1/checkout",
                data=json.dumps(checkout).encode(),
                headers={"Content-Type": "application/json"},
                method="POST",
            )
            with urllib.request.urlopen(request, timeout=5) as response:
                result = json.load(response)
                assert response.status == 200
                assert result["status"] == "simulated_success"
                assert result["total_cents"] == 2500
            print("PASS: /api/v1/checkout")

            with urllib.request.urlopen(base + "/metrics", timeout=5) as response:
                assert response.status == 200
                assert b"releaseshield_http_requests_total" in response.read()
            print("PASS: /metrics")
            print("HTTP SMOKE PASSED: server was started and stopped on a free port")

        except Exception:
            log.flush()
            log.seek(0)
            print("=== UVICORN DIAGNOSTIC LOG ===", file=sys.stderr)
            print(log.read()[-6000:], file=sys.stderr)
            raise
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()


if __name__ == "__main__":
    smoke_test()
