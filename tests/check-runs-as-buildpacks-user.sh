#!/usr/bin/env bash
# The app image is built with Cloud Native Buildpacks (paruff/fawkes#3220). Its app and Python
# under /workspace and /layers belong to the builder's CNB user and group, 1001, so the pod must
# run as that user and group to read its own files.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

python3 - <<'PY'
import sys, yaml
docs = [d for d in yaml.safe_load_all(open("base/deployment.yaml")) if d]
rollout = next(d for d in docs if d["kind"] == "Rollout")
ctx = rollout["spec"]["template"]["spec"]["securityContext"]
want = {"runAsUser": 1001, "runAsGroup": 1001, "fsGroup": 1001}
got = {k: ctx.get(k) for k in want}
if got == want and ctx.get("runAsNonRoot") is True:
    print("PASS [base/deployment.yaml] the app runs as the Buildpacks user and group 1001")
    sys.exit(0)
print(f"FAIL [base/deployment.yaml] expected {want} with runAsNonRoot, got {got}")
sys.exit(1)
PY
