"""ReleaseShield Phase 1: measurable sample checkout API for canary experiments.

This is a simulated checkout service; it never accepts payment details or charges money.
"""
from __future__ import annotations

import asyncio
import hashlib
import json
import logging
import sys
import time
import uuid

from fastapi import FastAPI, HTTPException, Request, Response
from pydantic import BaseModel, Field
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

from app.config import Settings

LOGGER = logging.getLogger("releaseshield")
LOGGER.setLevel(logging.INFO)
LOGGER.propagate = False

if not LOGGER.handlers:
    handler = logging.StreamHandler(sys.stdout)
    handler.setLevel(logging.INFO)
    handler.setFormatter(logging.Formatter("%(message)s"))
    LOGGER.addHandler(handler)

REQUEST_COUNT = Counter(
    "releaseshield_http_requests_total",
    "HTTP requests made to ReleaseShield, excluding Prometheus scrapes",
    ("method", "route", "status"),
)
REQUEST_LATENCY = Histogram(
    "releaseshield_http_request_duration_seconds",
    "Server-side HTTP request duration in seconds",
    ("method", "route"),
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2, 5),
)


class LineItem(BaseModel):
    sku: str = Field(min_length=2, max_length=40, pattern=r"^[a-zA-Z0-9_-]+$")
    quantity: int = Field(ge=1, le=25)
    unit_price_cents: int = Field(ge=1, le=1_000_000)


class CheckoutRequest(BaseModel):
    cart_id: str = Field(min_length=3, max_length=60, pattern=r"^[a-zA-Z0-9_-]+$")
    items: list[LineItem] = Field(min_length=1, max_length=25)


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or Settings.from_environment()
    api = FastAPI(
        title="ReleaseShield — Delivery Reliability Lab",
        description="A measurable demo checkout API for secure canary and rollback exercises. No payments or persistence.",
        version=settings.release,
    )
    api.state.settings = settings

    @api.middleware("http")
    async def observe_requests(request: Request, call_next):
        request_id = uuid.uuid4().hex
        started = time.perf_counter()
        status = 500
        try:
            response = await call_next(request)
            status = response.status_code
            response.headers["X-Request-ID"] = request_id
            response.headers["X-Content-Type-Options"] = "nosniff"
            return response
        finally:
            seconds = time.perf_counter() - started
            # Use the template path only, never raw URLs, to avoid high-cardinality labels.
            matched = request.scope.get("route")
            route = getattr(matched, "path", "unmatched")
            if request.url.path != "/metrics":
                REQUEST_COUNT.labels(request.method, route, str(status)).inc()
                REQUEST_LATENCY.labels(request.method, route).observe(seconds)
            LOGGER.info(json.dumps({
                "event": "http_request",
                "request_id": request_id,
                "method": request.method,
                "route": route,
                "status": status,
                "duration_ms": round(seconds * 1000, 2),
                "release": settings.release,
            }))

    @api.get("/", tags=["service"])
    def root():
        return {"service": "releaseshield", "release": settings.release, "docs": "/docs"}

    @api.get("/health/live", tags=["health"])
    def liveness():
        return {"status": "alive"}

    @api.get("/health/ready", tags=["health"])
    def readiness():
        # Phase 1 has no external dependencies. This is process-level readiness only.
        return {"status": "ready", "release": settings.release}

    @api.get("/api/v1/version", tags=["service"])
    def version():
        return {"service": "releaseshield", "release": settings.release}

    @api.post("/api/v1/checkout", tags=["demo"])
    async def checkout(payload: CheckoutRequest):
        # Explicitly non-production failure injection enables deterministic future canary demos.
        if settings.fault_mode == "error":
            raise HTTPException(status_code=503, detail="Simulated upstream checkout failure")
        if settings.fault_mode == "slow":
            await asyncio.sleep(0.3)
        amount = sum(item.quantity * item.unit_price_cents for item in payload.items)
        # Deterministic demo identifier; not proof of exactly-once/idempotent processing.
        digest = hashlib.sha256(payload.cart_id.encode("utf-8")).hexdigest()[:12]
        return {
            "status": "simulated_success",
            "checkout_id": f"demo-{digest}",
            "item_count": sum(item.quantity for item in payload.items),
            "total_cents": amount,
            "release": settings.release,
            "disclaimer": "Synthetic demo only: no payment or order is processed",
        }

    @api.get("/metrics", include_in_schema=False)
    def metrics():
        return Response(content=generate_latest(), media_type=CONTENT_TYPE_LATEST)

    return api


app = create_app()
