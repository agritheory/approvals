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
		bash -c "cd '${BENCH_ROOT}/apps/approvals' && yarn --prefer-offline && yarn build"
else
	cd apps/approvals
	yarn --prefer-offline
	yarn build
	cd "${BENCH_ROOT}"
fi

bench build --app approvals
bench setup requirements --dev
bench --site test_site execute approvals.tests.setup.before_test

echo "BENCH VERSION NUMBERS:"
bench version
echo "SITE LIST-APPS:"
bench list-apps
