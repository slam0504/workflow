# Handoff: routing-telemetry-p1 (M2 Pure Domain & Read-Only Query)

- Worktree: `/Users/eason/playground/workflow-rt-p1`
- Stage: `routing-telemetry-p1` (M2)
- Git writes performed: none

## Changed Files

1. `teamwork-workflow/skill/scripts/l0-routing-telemetry.py` (new)
   - Pure domain layer strictly before `# CLI & I/O Outer Layer` (imports limited to `datetime`, `math`, `re`, `typing`; zero I/O imports or `open()` calls).
   - Exports `SCHEMA_VERSION`, `MAX_FILE_BYTES`, `MAX_LINE_BYTES`, `VALID_ROUTES`, `ROUTE_RANK`, `TelemetryValidationError`, `check_no_downgrade`, `validate_event`, and `summarize_events`.
   - Enforces exact key whitelists for `triage` (including nested `features`), `breaker` (`executed_abort is False`), and `outcome`, monotonic no-downgrade across all route pairs, strict UTC ISO-8601 parsing compatible with Python 3.9.6, and recursive string safety checks rejecting path patterns and control characters.
   - Outer layer after `# CLI & I/O Outer Layer` implements `resolve_safe_telemetry_path` (blocks `/tmp`, `/private/tmp`, `..`, NUL/control chars, symlink parents/targets via `os.lstat`, and containment escapes via `Path.resolve().is_relative_to()`), `read_telemetry_file` (`O_RDONLY | O_NOFOLLOW | O_NONBLOCK`, regular-file check, 1 MiB file cap, 8 KiB per-line UTF-8 byte cap, strict JSON rejecting `NaN`/`Infinity` and duplicate keys), and read-only `validate` / `summarize` subcommands with sanitized reason codes and no local path leaks.
2. `teamwork-workflow/skill/scripts/l0-state-gate.py` (modified)
   - Added `"telemetry": "l0-routing-telemetry.py"` to `_FORWARDED_SUBCOMMANDS`.
   - Added the `telemetry` subparser in `_build_parser()` for `--help`.

## Verification Results

All commands were executed inside `/Users/eason/playground/workflow-rt-p1` on Python 3.9.6 with `PYTHONDONTWRITEBYTECODE=1`:

1. `PYTHONDONTWRITEBYTECODE=1 python3 -B bdd-acceptance/tools/junit_runner.py --out .scratch/test-green-p1 --pattern "test_routing_telemetry_p1_bdd.py" tests` (cleaned `.scratch/test-green-p1` afterward): exit `0`, 2/2 passed (`WFRT_S01_1`, `WFRT_S01_2`), 0 failures, 0 errors, 0 skipped.
2. `PYTHONDONTWRITEBYTECODE=1 bash tests/triage/run.sh`: exit `0`, 16/16 unit/AST tests + 5/5 CLI checks + M1 parity check passed.
3. `PYTHONDONTWRITEBYTECODE=1 bash tests/breaker/run.sh`: exit `0`, 11/11 unit/AST tests + 12/12 CLI checks passed.
4. `PYTHONDONTWRITEBYTECODE=1 python3 -B teamwork-workflow/skill/scripts/l0-state-gate.py --help`: exit `0`, `telemetry` listed in subcommands.
5. `git status --porcelain --untracked-files=all`: exit `0`, only `M teamwork-workflow/skill/scripts/l0-state-gate.py` and `?? teamwork-workflow/skill/scripts/l0-routing-telemetry.py`.
6. Additional adversarial checks (scratch script outside worktree): exit `0` covering missing files (`validate` exit 2 vs `summarize --json` `unavailable` exit 0), >1 MiB `file_too_large`, >8 KiB `line_too_large`, `/tmp`/`/private/tmp`/`..`/symlink/dangling-symlink/external-symlink escapes, duplicate JSON keys, `NaN`, non-regular directory targets, default `.scratch` allowed-root, and zero local path leaks.

## Notes for Next Stage (M3)

- `l0-routing-telemetry.py` is structured so M3 write subcommands (`record-triage`, `record-breaker`, `record-outcome`) can reuse `validate_event`, `check_no_downgrade`, `resolve_safe_telemetry_path`, and `read_telemetry_file` without modifying the pure domain boundary or existing L0 modules.

## 整合者補充（送審前固定資訊）
- 基準 SHA（origin/feat/routing-telemetry）：`48b808f700ffa573b51238d1731de49eeff36940`
- 受審 SHA（origin/feat/routing-telemetry-p1-domain-query）：`17a267ba250a13c9ce2387ecf651c51bdcc0ed6e`
- 紅燈證據：`/Users/eason/playground/workflow-records/routing-telemetry/red-p1.md`（紅燈 commit `cbd93103e15775e3cc6568816b8c0d641d897346`）
- 核准紀錄：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-approval-v1.md`（v1，已通過 `--verify-chain`）
- 本階段驗收報告：`/Users/eason/playground/workflow-records/routing-telemetry/acceptance-run-p1.md`（`--run --cases WFRT_S01_1 WFRT_S01_2` 2/2 通過，exit 3）
- 審查要求：請依 `git-branch-workflow` §4.4 與 `bdd-acceptance` §9 嚴格審查純領域零 I/O 隔離、白名單、全等級禁降級、`executed_abort=false`、路徑與 symlink 安全、Python 3.9 相容性與既有 AST 守門。
