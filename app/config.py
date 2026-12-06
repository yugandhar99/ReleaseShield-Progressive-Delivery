"""Explicit, validated runtime configuration for a safe demo application."""
from __future__ import annotations

import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    release: str = "1.0.0"
    environment: str = "development"
    fault_mode: str = "none"
    allow_demo_faults: bool = False

    def __post_init__(self) -> None:
        if self.environment not in {"development", "test", "staging", "production"}:
            raise ValueError("APP_ENV must be development, test, staging, or production")
        if self.fault_mode not in {"none", "error", "slow"}:
            raise ValueError("Unknown demo fault mode")
        if self.fault_mode != "none" and (
            not self.allow_demo_faults or self.environment not in {"development", "test"}
        ):
            raise ValueError("Demo faults require explicit opt-in in development or test only")
        if not self.release or len(self.release) > 60:
            raise ValueError("APP_RELEASE must be between 1 and 60 characters")

    @classmethod
    def from_environment(cls) -> "Settings":
        return cls(
            release=os.getenv("APP_RELEASE", "1.0.0"),
            environment=os.getenv("APP_ENV", "development").lower(),
            fault_mode=os.getenv("RELEASESHIELD_DEMO_FAULT", "none").lower(),
            allow_demo_faults=os.getenv("RELEASESHIELD_ALLOW_DEMO_FAULTS", "false").lower()
            in {"true", "1", "yes"},
        )
