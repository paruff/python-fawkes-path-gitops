#!/usr/bin/env bash
# Chaos during the canary, dev only (fawkes #1942, #1805 criterion 3). The root kustomization
# (namespace fawkes, dev) injects network latency into the canary pods in a canary step; the
# alpha/beta/prod overlays must not.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

fail=0
check() { # dir, description, python expression over the parsed docs
  if kubectl kustomize "$1" | python3 -c "
import sys, yaml
docs = [d for d in yaml.safe_load_all(sys.stdin) if d]
by = {(d['kind'], d['metadata']['name']): d for d in docs}
steps = by[('Rollout', 'python-fawkes-path')]['spec']['strategy']['canary']['steps']
names = [t['templateName'] for s in steps for t in s.get('analysis', {}).get('templates', [])]
sys.exit(0 if ($3) else 1)"; then echo "PASS [$1] $2"; else echo "FAIL [$1] $2"; fail=1; fi
}

T="('AnalysisTemplate', 'python-fawkes-path-canary-chaos')"
check . "a canary step runs the chaos analysis after the smoke test" \
  "'python-fawkes-path-canary-chaos' in names and names.index('python-fawkes-path-canary-chaos') > names.index('python-fawkes-path-smoke-test')"
check . "the chaos analysis targets the canary's pod-template hash" \
  "any(a.get('valueFrom', {}).get('podTemplateHashValue') == 'Latest' for s in steps for a in s.get('analysis', {}).get('args', []))"
check . "the chaos analysis is a Job that fails the run on its first failure" \
  "(lambda m: 'job' in m['provider'] and m.get('failureLimit', 0) == 0)(by[$T]['spec']['metrics'][0])"
check . "the Job may only manage NetworkChaos in its own namespace" \
  "by[('Role', 'python-fawkes-path-canary-chaos')]['rules'] == [{'apiGroups': ['chaos-mesh.org'], 'resources': ['networkchaos'], 'verbs': ['get', 'create', 'delete']}] and ('RoleBinding', 'python-fawkes-path-canary-chaos') in by"
for o in overlays/*; do
  check "$o" "no chaos outside dev" "'python-fawkes-path-canary-chaos' not in names and $T not in by"
done
exit $fail
