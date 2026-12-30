# Handoff: routing-telemetry-p1 (M2 Pure Domain & Read-Only Query)

- Worktree: `/Users/eason/playground/workflow-rt-p1`
- Branch: `feat/routing-telemetry-p1-domain-query`
- Stage: `routing-telemetry-p1` (M2, R2 fix pass)
- Git writes performed by builder: none (staging, commit, and push deferred to integrator)

## Full Phase Scope (`48b808f..HEAD` + R2 Pending Changes)

The complete review scope for `routing-telemetry-p1` spans 7 files (4 tracked since R1 plus 3 added in R2):

1. `docs/acceptance/routing-telemetry.tests.md` (added in red commit `cbd9310`; unchanged in R2)
   - Registers `WFRT_S01_1` and `WFRT_S01_2` mapping to `tests/test_routing_telemetry_p1_bdd.py`.
2. `tests/test_routing_telemetry_p1_bdd.py` (added in red commit `cbd9310`; updated in R2)
   - BDD acceptance suite for `WFRT_S01_1` and `WFRT_S01_2` (class/method names and `AC-ASSERT` comments preserved).
3. `teamwork-workflow/skill/scripts/l0-routing-telemetry.py` (added in R1 `17a267b`; updated in R2)
   - Pure domain layer before `# CLI & I/O Outer Layer` (only `__future__`, `datetime`, `math`, `re`, `typing`; zero I/O imports or `open()` calls) and read-only `validate` / `summarize` CLI outer layer.
4. `teamwork-workflow/skill/scripts/l0-state-gate.py` (modified in R1 `17a267b`; unchanged in R2)
   - Registers `"telemetry": "l0-routing-telemetry.py"` in `_FORWARDED_SUBCOMMANDS` and adds the `telemetry` subparser for `--help`.
5. `tests/telemetry/test_domain.py` (added in R2)
   - Pure domain unit and AST tests aligned with `plan.md` M2 verification commands.
6. `tests/telemetry/test_summarize.py` (added in R2)
   - Read-only CLI security boundary and format tests via `l0-state-gate.py telemetry`.
7. `tests/telemetry/run.sh` (added in R2, executable `0755`, Bash 3.2 compatible)
   - Executes `test_domain.py`, `test_summarize.py`, and CLI smoke checks using `.scratch/` with `trap` cleanup.

## R2 Fixes (Addressing `review-p1-r1.md` B1–B4, S1–S2)

- **B1 (Closed enum whitelists)**:
  - Defined `VALID_RISK_TAGS: FrozenSet[str]` (35 canonical tags matching `l0-triage.py` `HARD_RISK_TAGS`) and `VALID_BREAKER_REASON_CODES: FrozenSet[str]` (13 canonical reason codes from `l0-circuit-breaker.py`) in the pure domain layer of `l0-routing-telemetry.py` without importing sibling scripts.
  - Tightened `_validate_risk_tags` (`invalid_risk_tag`) and `_validate_reason_codes` (`invalid_reason_code`) to accept only registered enum values (`[]` allowed when untripped), rejecting free text such as `'請幫我整理這份文件'` and unregistered tokens such as `'unknown_custom_tag_999'` or `'not_a_real_reason_987'`.
  - Updated synthetic valid events in `tests/test_routing_telemetry_p1_bdd.py` to use `["security_boundary", "l0_gate"]`, `[]`, and `["consecutive_failures_threshold_reached", "scope_out_of_bounds"]`, added free-text and unknown-code counterexamples, and replaced `with self.subTest(...):` with direct loop assertions so JUnit emits unique testcase entries.
- **B2 (`task_id` vs. path-traversal separation)**:
  - Separated top-level `task_id` validation (`_validate_task_id` with `_TASK_ID_RE` and `allow_double_dot=True` in `_check_safe_string`) from general string and path-traversal checks.
  - Valid identifiers containing internal `..` (e.g. `"a..b"`) pass `validate_event`, while `".."`, `".a"`, `"../outside"`, `"a/../b"`, `"a\\..\\b"`, control characters, and `/Users/` remain rejected. Non-`task_id` strings keep strict `".."` rejection.
- **B3 (CLI invalid subcommand path leak fix)**:
  - Added `_KNOWN_COMMANDS = frozenset({"validate", "summarize"})` in the outer layer of `l0-routing-telemetry.py`; `main()` emits `"command": None` for any unrecognized subcommand so stdout and stderr never echo raw user input or local paths.
  - Added subprocess tests passing an invalid path-like subcommand to `l0-state-gate.py telemetry`, asserting exit `2`, `"command": None`, and zero path fragments in stdout and stderr.
- **B4 (`tests/telemetry/` module suite and `run.sh`)**:
  - Added `tests/telemetry/test_domain.py` (9 tests), `tests/telemetry/test_summarize.py` (10 tests), and `tests/telemetry/run.sh` (8 CLI smoke checks).
  - Kept all `tests/telemetry/*` method names and files free of `WFRT_S\d{2}_\d+` IDs so `ac_trace.py --tests tests` reports no unregistered BDD cases.
- **S1 (`executed_abort=0` and strict `int` summary type checks)**:
  - Added integer `0` to `executed_abort` counterexamples in `tests/test_routing_telemetry_p1_bdd.py`, `tests/telemetry/test_domain.py`, and `tests/telemetry/test_summarize.py`.
  - Added `type(val) is int` assertions for every integer counter and route-distribution entry in both `zero` and `available` summaries (domain and CLI JSON outputs).
- **S2 (Complete scope in handoff)**:
  - Updated this handoff to document the full `48b808f..HEAD` + R2 diff scope (including red-commit BDD files), exact R2 fixes, and measured verification output.

## Verification Results (R2)

Executed in `/Users/eason/playground/workflow-rt-p1` on `/usr/bin/python3` (`Python 3.9.6`) and `/bin/bash` (`GNU bash 3.2.57(1)-release`) with `PYTHONDONTWRITEBYTECODE=1`:

1. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B -m unittest discover -s tests/telemetry -p "test_domain.py" -v`: exit `0`, `Ran 9 tests` (`OK`).
2. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B -m unittest discover -s tests/telemetry -p "test_summarize.py" -v`: exit `0`, `Ran 10 tests` (`OK`).
3. `PYTHONDONTWRITEBYTECODE=1 bash tests/telemetry/run.sh`: exit `0`, 9 domain tests + 10 CLI tests + 8 smoke checks passed.
4. `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B bdd-acceptance/tools/junit_runner.py --out .scratch/test-r2-p1 --pattern "test_routing_telemetry_p1_bdd.py" tests` (cleaned `.scratch/test-r2-p1` after verifying `junit.xml`): exit `0`, `Ran 2 tests: 0 failure(s), 0 error(s), 0 skipped` (2 unique `<testcase>` entries for `WFRT_S01_1` and `WFRT_S01_2`).
5. `PYTHONDONTWRITEBYTECODE=1 bash tests/triage/run.sh`: exit `0`, 16 unit/AST tests + 5 CLI checks + M1 parity check passed.
6. `PYTHONDONTWRITEBYTECODE=1 bash tests/breaker/run.sh`: exit `0`, 11 unit/AST tests + 12 CLI checks passed.
7. `git status --porcelain --untracked-files=all` and `git diff --check`: exit `0`; only the 5 allowed repo files are modified/untracked, zero `__pycache__`, zero leftover R2 `.scratch` directories.

## Notes for Next Stage (M3)

- `l0-routing-telemetry.py` exposes `VALID_RISK_TAGS`, `VALID_BREAKER_REASON_CODES`, `validate_event`, `check_no_downgrade`, `resolve_safe_telemetry_path`, and `read_telemetry_file` so M3 write subcommands (`record-triage`, `record-breaker`, `record-outcome`) can reuse the same domain and path-security invariants without altering sibling L0 modules.

## 整合者補充（送審前固定資訊）
- 基準 SHA（origin/feat/routing-telemetry）：`48b808f700ffa573b51238d1731de49eeff36940`
- 受審 SHA（origin/feat/routing-telemetry-p1-domain-query）：`444c2424cc9f453d281a097cca6fe02497c0ebdc`
- 紅燈證據：`/Users/eason/playground/workflow-records/routing-telemetry/red-p1.md`（紅燈 commit `cbd93103e15775e3cc6568816b8c0d641d897346`）
- 核准紀錄：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-approval-v1.md`（v1，已通過 `--verify-chain`）
- 本階段驗收報告：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-p1.md`（`--run --cases WFRT_S01_1 WFRT_S01_2` 2/2 通過，Python 3.9.6，exit 3）
- 審查要求：請依 `git-branch-workflow` §4.4 與 `bdd-acceptance` §9 嚴格審查純領域零 I/O 隔離、封閉列舉白名單、`task_id` 與路徑穿越分離、CLI 非法子命令路徑不洩漏、全等級禁降級、`executed_abort=false`、`tests/telemetry/` 套件、Python 3.9 相容性與既有 AST 守門。
