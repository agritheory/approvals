#!/bin/bash
# Install approvals into the prebuilt bench at BENCH_ROOT.

set -euo pipefail

BENCH_ROOT="${BENCH_ROOT:-/opt/bench}"

if [ "${ACT:-}" != "true" ]; then
	python -m compileall -f -x '/(\.git|node_modules|\.venv)/' "${GITHUB_WORKSPACE}"
fi
if grep -lr --exclude-dir=node_modules "^<<<<<<< " "${GITHUB_WORKSPACE}"; then
	echo "Found merge conflicts"
	exit 1
fi

cd "${BENCH_ROOT}"

bench get-app approvals "${GITHUB_WORKSPACE}" --skip-assets
bench --site test_site install-app approvals
# Flyin reads install_apps before falling back to the bench-wide apps.txt.
installed_apps=$(bench --site test_site list-apps --format json | \
	env/bin/python -c 'import json, sys; print(json.dumps(json.load(sys.stdin)["test_site"]))')
echo "Flyin site apps: ${installed_apps}"
bench --site test_site set-config install_apps "${installed_apps}" --parse
bench set-config -g server_script_enabled 1
bench --site test_site set-config allow_tests 1 --parse
bench --site test_site set-config developer_mode 1 --parse
bench --site test_site set-config throttle_user_limit 100 --parse
bench --site test_site set-config host_name http://test_site:8000
bench --site test_site set-config auto_email_id test@example.com
bench --site test_site set-config mail_server smtp.example.com
bench --site test_site set-config mail_login test@example.com
bench --site test_site set-config mail_password test

if id frappe >/dev/null 2>&1; then
	runuser -u frappe --preserve-environment -- env \
		HOME=/home/frappe \
		USER=frappe \
		LOGNAME=frappe \
		PATH="/opt/bench/env/bin:${PATH}" \
		yarn --cwd "${BENCH_ROOT}/apps/approvals" --prefer-offline
else
	yarn --cwd apps/approvals --prefer-offline
fi

# Frappe links public assets and runs the app's yarn build, including Flyin.
bench build --app approvals
env/bin/python - <<'PY'
import json
import sys
from pathlib import Path

print("Bench Python:", sys.version)
sites = Path("sites")
print("Bench apps:", (sites / "apps.txt").read_text().splitlines())
assets = json.loads((sites / "assets/assets.json").read_text())
for bundle in ("approvals.bundle.js", "flyin.desk.bundle.js"):
    path = assets.get(bundle)
    if not path or not (sites / path.lstrip("/")).is_file():
        raise SystemExit(f"Missing Desk asset: {bundle} -> {path}")
    print(f"Desk asset: {bundle} -> {path}")
PY
bench --site test_site clear-cache
bench setup requirements --dev
bench --site test_site execute approvals.tests.setup.before_test

echo "BENCH VERSION NUMBERS:"
bench version
echo "SITE LIST-APPS:"
bench list-apps
