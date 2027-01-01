"""Strict result contract shared by packaging and the standalone native runner."""
import re

CONTROLLER_IDS = {f"T{i:02d}" for i in (12, 21, 22, 24, 29, 32)} | {f"C{i:02d}" for i in range(1, 12)} | {"A04", "A05", "A06", "A07", "A08", "A09", "A10", "A11", "A12", "A13", "A14", "A15", "A16", "A17", "A18", "A19", "A20", "A21", "A22"}
VIEWER_IDS = ({f"T{i:02d}" for i in range(1, 38)} - CONTROLLER_IDS - {"T06"}) | {
    "T06a", "T06b", "T06c"
} | {f"V{i:02d}" for i in range(1, 21)} | {f"L{i:02d}" for i in range(1, 16)} | {"B01", "B02", "B03", "B04", "B05", "B06", "B07", "B08"}
EXPECTED = {"viewer": VIEWER_IDS, "controller": CONTROLLER_IDS}


def verify_navigation_result(suite, stdout, returncode=0):
    expected = EXPECTED[suite]
    if returncode != 0:
        raise RuntimeError(f"{suite} navigation failed: exit {returncode}")
    if "FAIL" in stdout:
        raise RuntimeError(f"{suite} navigation reported FAIL")
    ids = []
    for line in stdout.splitlines():
        if line.startswith("PASS:"):
            match = re.fullmatch(r"PASS: ([A-Z][0-9]{2}[a-z]?) .+", line)
            if not match:
                raise RuntimeError(f"{suite} malformed check result")
            ids.append(match[1])
    if len(ids) != len(set(ids)) or set(ids) != expected:
        raise RuntimeError(f"{suite} invalid checks: missing={sorted(expected-set(ids))}, "
                           f"unexpected={sorted(set(ids)-expected)}, duplicates={len(ids)-len(set(ids))}")
    marker = f"NAVIGATION {suite.upper()} PASS {len(expected)}"
    if stdout.splitlines().count(marker) != 1:
        raise RuntimeError(f"{suite} missing or duplicate completion marker")
    return sorted(ids)
