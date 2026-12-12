"""HTTP contracts and metric verification: actual ASGI calls with TestClient."""
from __future__ import annotations 

import re

import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app


@pytest.fixture
def client():
    with TestClient(create_app(Settings(environment="test", release="1.7.3"))) as test_client:
        yield test_client


@pytest.fixture
def checkout_payload():
    return {"cart_id": "cart_123", "items": [
        {"sku": "BOOK_A", "quantity": 2, "unit_price_cents": 1599},
        {"sku": "CABLE_B", "quantity": 1, "unit_price_cents": 750},
    ]}


def test_root_reports_service_and_docs(client):
    result = client.get("/")
    assert result.status_code == 200
    assert result.json() == {"service": "releaseshield", "release": "1.7.3", "docs": "/docs"}


def test_live_probe(client):
    assert client.get("/health/live").json() == {"status": "alive"}


def test_ready_probe(client):
    assert client.get("/health/ready").json() == {"status": "ready", "release": "1.7.3"}


def test_version_endpoint(client):
    assert client.get("/api/v1/version").json()["release"] == "1.7.3"


def test_documentation_available(client):
    assert client.get("/docs").status_code == 200
    assert client.get("/openapi.json").status_code == 200


def test_checkout_returns_synthetic_result(client, checkout_payload):
    r = client.post("/api/v1/checkout", json=checkout_payload)
    assert r.status_code == 200
    assert r.json()["status"] == "simulated_success"
    assert r.json()["item_count"] == 3
    assert r.json()["total_cents"] == 3948
    assert r.json()["checkout_id"].startswith("demo-")
    assert "no payment" in r.json()["disclaimer"]


def test_checkout_is_deterministic_but_not_persistent(client, checkout_payload):
    a = client.post("/api/v1/checkout", json=checkout_payload).json()["checkout_id"]
    b = client.post("/api/v1/checkout", json=checkout_payload).json()["checkout_id"]
    assert a == b


@pytest.mark.parametrize("bad_items", [[], [{"sku": "x", "quantity": 1, "unit_price_cents": 100}],
    [{"sku": "AB", "quantity": 0, "unit_price_cents": 100}],
    [{"sku": "AB", "quantity": 1, "unit_price_cents": -1}]])
def test_checkout_rejects_invalid_items(client, bad_items):
    assert client.post("/api/v1/checkout", json={"cart_id": "valid_cart", "items": bad_items}).status_code == 422


def test_checkout_rejects_bad_cart_id(client, checkout_payload):
    checkout_payload["cart_id"] = "not a valid cart"
    assert client.post("/api/v1/checkout", json=checkout_payload).status_code == 422


def test_checkout_requires_json_body(client):
    assert client.post("/api/v1/checkout").status_code == 422


def test_request_correlation_header_and_security_header(client):
    r = client.get("/health/live")
    assert re.fullmatch(r"[0-9a-f]{32}", r.headers["x-request-id"])
    assert r.headers["x-content-type-options"] == "nosniff"


def test_every_request_gets_unique_id(client):
    a = client.get("/health/live").headers["x-request-id"]
    b = client.get("/health/live").headers["x-request-id"]
    assert a != b


def test_metrics_expose_counter_and_latency(client):
    client.get("/health/live")
    response = client.get("/metrics")
    assert response.status_code == 200
    assert "releaseshield_http_requests_total" in response.text
    assert "releaseshield_http_request_duration_seconds_bucket" in response.text
    assert 'route="/health/live"' in response.text


def test_no_raw_404_paths_in_metrics(client):
    client.get("/private/high-cardinality-path-999999")
    text = client.get("/metrics").text
    assert "private/high-cardinality" not in text
    assert 'route="unmatched"' in text
