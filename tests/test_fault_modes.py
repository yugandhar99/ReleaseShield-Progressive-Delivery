"""Fault injection is opt-in, non-production and testable."""
import time 

import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app

PAYLOAD = {"cart_id": "cart_good", "items": [{"sku": "SKU_12", "quantity": 1, "unit_price_cents": 100}]}


def test_bad_release_yields_controlled_http_503():
    config = Settings(environment="test", release="2.0.0-broken", fault_mode="error", allow_demo_faults=True)
    with TestClient(create_app(config)) as client:
        r = client.post("/api/v1/checkout", json=PAYLOAD)
        assert r.status_code == 503
        assert r.json()["detail"] == "Simulated upstream checkout failure"
        assert client.get("/health/live").status_code == 200
        assert 'status="503"' in client.get("/metrics").text


def test_slow_release_causes_measurable_latency():
    config = Settings(environment="test", fault_mode="slow", allow_demo_faults=True)
    with TestClient(create_app(config)) as client:
        start = time.perf_counter()
        r = client.post("/api/v1/checkout", json=PAYLOAD)
        elapsed = time.perf_counter() - start
        assert r.status_code == 200
        assert elapsed >= 0.28


@pytest.mark.parametrize("env", ["staging", "production"])
def test_fault_injection_prohibited_outside_local_test(env):
    with pytest.raises(ValueError, match="Demo faults"):
        Settings(environment=env, fault_mode="error", allow_demo_faults=True)


def test_fault_injection_requires_explicit_opt_in():
    with pytest.raises(ValueError, match="explicit opt-in"):
        Settings(environment="development", fault_mode="error")


def test_unknown_fault_mode_rejected():
    with pytest.raises(ValueError, match="Unknown"):
        Settings(environment="test", fault_mode="break-everything")


def test_unknown_environment_rejected():
    with pytest.raises(ValueError, match="APP_ENV"):
        Settings(environment="prd")


def test_release_version_required():
    with pytest.raises(ValueError, match="APP_RELEASE"):
        Settings(release="")


def test_read_settings_from_environment(monkeypatch):
    monkeypatch.setenv("APP_RELEASE", "3.0.1")
    monkeypatch.setenv("APP_ENV", "TEST")
    monkeypatch.setenv("RELEASESHIELD_ALLOW_DEMO_FAULTS", "TRUE")
    monkeypatch.setenv("RELEASESHIELD_DEMO_FAULT", "SLOW")
    config = Settings.from_environment()
    assert config.environment == "test"
    assert config.release == "3.0.1"
    assert config.allow_demo_faults
    assert config.fault_mode == "slow"
