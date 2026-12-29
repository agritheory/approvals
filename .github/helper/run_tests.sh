#!/usr/bin/env bash
# Runs as root in the job container; pytest itself runs as the frappe user that owns the bench.
set -euo pipefail

export BENCH_ROOT="${BENCH_ROOT:-/opt/bench}"

bash "$(dirname "${BASH_SOURCE[0]}")/ensure_bench_web.sh"

cd "${BENCH_ROOT}"
env/bin/python -m playwright install-deps chromium

runuser -u frappe --preserve-environment -- env \
	HOME=/home/frappe USER=frappe LOGNAME=frappe \
	bash -c '
		set -euo pipefail
		source env/bin/activate
		python -m playwright install chromium
		pytest apps/approvals/approvals/tests \
			--browser chromium \
			--cov=approvals \
			--cov-report=xml:apps/approvals/coverage.xml \
			--cov-report=term-missing \
			--disable-warnings -s | tee apps/approvals/pytest-coverage.txt
	'
