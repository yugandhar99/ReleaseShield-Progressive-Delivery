"""Enforce ReleaseShield's container vulnerability policy."""
import json
import sys
from collections import Counter
from pathlib import Path

if len(sys.argv) != 2:
    sys.exit("Usage: python scripts/check_trivy_report.py REPORT.json")

path = Path(sys.argv[1])

try:
    report = json.loads(path.read_text(encoding="utf-8"))
except (OSError, ValueError) as exc:
    sys.exit(f"FAIL: Cannot read Trivy report: {exc}")

results = report.get("Results")
if not isinstance(results, list) or not results:
    sys.exit("FAIL: Missing or empty Trivy scan results")

findings = []
for result in results:
    vulnerabilities = result.get("Vulnerabilities") or []
    if not isinstance(vulnerabilities, list):
        sys.exit("FAIL: Malformed vulnerability results")
    findings.extend(vulnerabilities)

counts = Counter(v.get("Severity") for v in findings)

critical = [
    v for v in findings
    if v.get("Severity") == "CRITICAL"
]
fixable_high = [
    v for v in findings
    if v.get("Severity") == "HIGH" and v.get("FixedVersion")
]
unfixed_high = [
    v for v in findings
    if v.get("Severity") == "HIGH" and not v.get("FixedVersion")
]

print("=== RELEASESHIELD SECURITY GATE ===")
print("CRITICAL:", len(critical))
print("HIGH:", counts["HIGH"])
print("HIGH with available fixes:", len(fixable_high))
print("HIGH without available fixes:", len(unfixed_high))
print("Other severity findings:",
      {k: v for k, v in counts.items()
       if k not in ("HIGH", "CRITICAL")})

if critical or fixable_high:
    print("\nFAIL: Security policy violation")
    for v in critical + fixable_high:
        print(v.get("VulnerabilityID"),
              v.get("PkgName"),
              v.get("Severity"),
              "Fix:", v.get("FixedVersion") or "Unavailable")
    sys.exit(1)

print("\nPASS: No CRITICAL or fixable HIGH findings")
if unfixed_high:
    print("WARNING: Unfixed HIGH findings require review")
