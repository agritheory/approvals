#!/usr/bin/env bash
set -euo pipefail

BENCH_ROOT="${BENCH_ROOT:-/opt/bench}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

bash "${SCRIPT_DIR}/ensure_bench_web.sh"

cd "${BENCH_ROOT}"
set -o pipefail

if [[ "$(id -u)" -eq 0 ]] && id frappe >/dev/null 2>&1; then
	# shellcheck disable=SC1091
	source env/bin/activate
	python -m playwright install-deps chromium
	runuser -u frappe --preserve-environment -- env \
		HOME=/home/frappe \
		USER=frappe \
		LOGNAME=frappe \
		PATH="/opt/bench/env/bin:${PATH}" \
		bash -c "cd '${BENCH_ROOT}' && set -o pipefail && source env/bin/activate && python -m playwright install chromium && pytest apps/approvals/approvals/tests --browser chromium --cov=approvals --cov-report=xml --cov-report=term-missing --disable-warnings -s | tee apps/approvals/pytest-coverage.txt"
else
	# shellcheck disable=SC1091
	source env/bin/activate
	python -m playwright install --with-deps chromium
	pytest apps/approvals/approvals/tests \
		--browser chromium \
		--cov=approvals \
		--cov-report=xml \
		--cov-report=term-missing \
		--disable-warnings -s | tee apps/approvals/pytest-coverage.txt
fi
