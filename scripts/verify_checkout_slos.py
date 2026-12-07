"""Capture live checkout SLI evidence from local Prometheus."""
import json
import re
import subprocess
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import urlopen

CTX = "kind-releaseshield-lab"
SELECTOR = 'namespace="releaseshield",method="POST",route="/api/v1/checkout"'

total = f"sum(rate(releaseshield_http_requests_total{{{SELECTOR}}}[5m]))"
good = f"sum(rate(releaseshield_http_requests_total{{{SELECTOR},status=~\"2..\"}}[5m]))"
fast = f"sum(rate(releaseshield_http_request_duration_seconds_bucket{{{SELECTOR},le=\"0.25\"}}[5m]))"
observed = f"sum(rate(releaseshield_http_request_duration_seconds_count{{{SELECTOR}}}[5m]))"

queries = {
    "checkout_rate_per_second": total,
    "successful_rate_per_second": good,
    "within_250ms_rate_per_second": fast,
    "latency_observation_rate_per_second": observed,
}

with tempfile.TemporaryFile(mode="w+t") as log:
    proc = subprocess.Popen(
        [
            "kubectl", "--context", CTX,
            "-n", "monitoring", "port-forward",
            "--address=127.0.0.1",
            "svc/monitoring-kube-prometheus-prometheus",
            ":9090",
        ],
        stdout=log,
        stderr=subprocess.STDOUT,
    )

    try:
        port = None
        for _ in range(60):
            log.seek(0)
            content = log.read()
            match = re.search(
                r"Forwarding from 127\.0\.0\.1:(\d+) -> 9090",
                content,
            )
            if match:
                port = match.group(1)
                break
            if proc.poll() is not None:
                raise RuntimeError("Port forwarding failed: " + content)
            time.sleep(0.25)

        if not port:
            raise RuntimeError("Prometheus connection not established")

        measurements = {}
        for name, expression in queries.items():
            url = (
                f"http://127.0.0.1:{port}/api/v1/query?"
                + urlencode({"query": expression})
            )
            with urlopen(url, timeout=15) as response:
                payload = json.load(response)

            if payload["status"] != "success":
                raise RuntimeError(f"Prometheus query failed: {name}")

            result = payload["data"]["result"]
            measurements[name] = (
                float(result[0]["value"][1]) if result else None
            )

        request_rate = measurements["checkout_rate_per_second"]
        latency_rate = measurements["latency_observation_rate_per_second"]

        if not request_rate or not latency_rate:
            raise RuntimeError(
                "Insufficient recent checkout traffic. "
                "No SLO pass can be established."
            )

        availability = 100 * (
            (measurements["successful_rate_per_second"] or 0)
            / request_rate
        )
        latency = 100 * (
            (measurements["within_250ms_rate_per_second"] or 0)
            / latency_rate
        )

        report = {
            "captured_at_utc": datetime.now(timezone.utc).isoformat(),
            "window": "5m",
            "environment": "local Kind demonstration",
            "measurements": measurements,
            "availability_percent": round(availability, 3),
            "latency_within_250ms_percent": round(latency, 3),
            "availability_target_percent": 99,
            "latency_target_percent": 95,
            "availability_pass": availability >= 99,
            "latency_pass": latency >= 95,
            "queries": queries,
        }

        folder = Path("evidence/phase5/slo")
        folder.mkdir(parents=True, exist_ok=True)
        path = folder / (
            datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
            + "-checkout-slo.json"
        )
        path.write_text(json.dumps(report, indent=2) + "\n")

        print(json.dumps(report, indent=2))
        print("Evidence saved:", path)

    finally:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
