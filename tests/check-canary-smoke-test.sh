#!/usr/bin/env bash
# A failed smoke test against the canary must abort the rollout (fawkes #1805, criterion 2).
# Checks the rendered manifests of the root and every overlay.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

fail=0
for dir in . overlays/*; do
  out=$(kubectl kustomize "$dir")
  check() { # description, python expression over the parsed docs
    if python3 -c "
import sys, yaml
docs = [d for d in yaml.safe_load_all(sys.stdin) if d]
by = {(d['kind'], d['metadata']['name']): d for d in docs}
ro = by[('Rollout', 'python-fawkes-path')]
canary = ro['spec']['strategy']['canary']
sys.exit(0 if ($2) else 1)" <<< "$out"; then echo "PASS [$dir] $1"; else echo "FAIL [$dir] $1"; fail=1; fi
  }
  check "Rollout names a canaryService that exists" \
    "('Service', canary.get('canaryService')) in by"
  check "a step runs the smoke-test analysis after traffic shifts to the canary" \
    "any(s.get('analysis', {}).get('templates') == [{'templateName': 'python-fawkes-path-smoke-test'}] for s in canary['steps'][1:])"
  check "the smoke-test template is a Job that fails the run on its first failure" \
    "(lambda m: 'job' in m['provider'] and m.get('failureLimit', 0) == 0)(by[('AnalysisTemplate', 'python-fawkes-path-smoke-test')]['spec']['metrics'][0])"
  check "the smoke test targets the canary Service, not the stable one" \
    "canary['canaryService'] in str(by[('AnalysisTemplate', 'python-fawkes-path-smoke-test')]['spec'])"
done
exit $fail
