"""Verify request IDs in actual application stdout."""

import json 
import re
import subprocess
import sys


def test_checkout_request_id_matches_stdout_log():
    script = '''
import json
from fastapi.testclient import TestClient
from app.config import Settings
from app.main import create_app

payload = {
    "cart_id": "correlation_test_123",
    "items": [
        {
            "sku": "BOOK_01",
            "quantity": 1,
            "unit_price_cents": 1299
        }
    ]
}

app = create_app(
    Settings(environment="test", release="1.7.3")
)

with TestClient(app) as client:
    response = client.post(
        "/api/v1/checkout",
        json=payload
    )

assert response.status_code == 200

print(json.dumps({
    "event": "test_response",
    "request_id": response.headers["X-Request-ID"],
    "status": response.status_code
}))
'''

    result = subprocess.run(
        [sys.executable, "-c", script],
        capture_output=True,
        text=True,
        check=True,
        timeout=30,
    )

    records = []

    for line in result.stdout.splitlines():
        try:
            records.append(json.loads(line))
        except json.JSONDecodeError:
            continue

    responses = [
        item for item in records
        if item.get("event") == "test_response"
    ]

    assert len(responses) == 1

    request_id = responses[0]["request_id"]
    assert re.fullmatch(r"[0-9a-f]{32}", request_id)

    matches = [
        item for item in records
        if item.get("event") == "http_request"
        and item.get("request_id") == request_id
    ]

    assert len(matches) == 1, (
        "Matching request ID not found in application stdout"
    )

    event = matches[0]

    assert event["method"] == "POST"
    assert event["route"] == "/api/v1/checkout"
    assert event["status"] == 200
    assert event["release"] == "1.7.3"
    assert isinstance(event["duration_ms"], (int, float))
    assert event["duration_ms"] >= 0
