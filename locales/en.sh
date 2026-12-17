#!/usr/bin/env bash
# English (en) locale catalog for workflow CLI tools (fallback locale)
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning

wf_locale_lookup_en() {
  case "${1:-}" in
    install.usage.header) printf '%s' 'Usage: %s [OPTIONS]' ;;
    install.usage.options_title) printf '%s' 'Options:' ;;
    install.usage.opt_agents) printf '%s' '  --agents <csv>       Comma-separated agent IDs (e.g. agy,claude,codex)' ;;
    install.usage.opt_host) printf '%s' '  --host <id>          Agent ID for host role' ;;
    install.usage.opt_planner) printf '%s' '  --planner <id>       Agent ID for planner role' ;;
    install.usage.opt_auditor) printf '%s' '  --auditor <id>       Agent ID for auditor role' ;;
    install.usage.opt_reviewer) printf '%s' '  --reviewer <id>      Optional agent ID for reviewer role (defaults to auditor)' ;;
    install.usage.opt_skills) printf '%s' '  --skills <csv>       Comma-separated skills (default: %s)' ;;
    install.usage.opt_home) printf '%s' '  --home <dir>         Override home directory for config and skills' ;;
    install.usage.opt_project_dir) printf '%s' '  --project-dir <dir>  Install skills and roles.conf into project <dir>' ;;
    install.usage.opt_copy) printf '%s' '  --copy               Copy self-contained workflow runtime into <project-dir>/.workflow (requires --project-dir)' ;;
    install.usage.opt_isolation) printf '%s' '  --isolation <mode>   Default isolation mode in roles.conf (auto|external-cli|host-subtask)' ;;
    install.usage.opt_config) printf '%s' '  --config <path>      Override roles.conf path' ;;
    install.usage.opt_non_interactive) printf '%s' '  --non-interactive    Run without stdin prompts (requires --agents)' ;;
    install.usage.opt_dry_run) printf '%s' '  --dry-run            Preview planned changes without writing files' ;;
    install.usage.opt_backup) printf '%s' '  --backup             Rename conflicting targets to <target>.bak.<epoch>' ;;
    install.usage.opt_status) printf '%s' '  --status             Print current installation config and symlink status' ;;
    install.usage.opt_with_rag) printf '%s' '  --with-rag <path>    Enable ai-harness RAG integration at <path>' ;;
    install.usage.opt_rag_db) printf '%s' '  --rag-db <path>      SQLite RAG database path (requires --with-rag)' ;;
    install.usage.opt_rag_repo_url) printf '%s' '  --rag-repo-url <url> Override ai-harness git repository URL for cloning' ;;
    install.usage.opt_ac_root) printf '%s' '  --ac-root <path>     Enable agent-context local memory integration at <path>' ;;
    install.usage.opt_ac_python) printf '%s' '  --ac-python <path>   Python >=3.13 interpreter for agent-context (requires --ac-root)' ;;
    install.usage.opt_ac_config_dir) printf '%s' '  --ac-config-dir <path> Optional agent-context config directory (requires --ac-root)' ;;
    install.usage.opt_ac_local_config) printf '%s' '  --ac-local-config <path> Optional agent-context local config file (requires --ac-root)' ;;
    install.usage.opt_help) printf '%s' '  -h, --help           Show this help message' ;;

    install.prompt.available_agents) printf '%s' 'Available AI agents:' ;;
    install.prompt.cli_found) printf '%s' 'found' ;;
    install.prompt.cli_not_found) printf '%s' 'not found' ;;
    install.prompt.select_agents) printf '%s' 'Select agents (comma-separated IDs or numbers, e.g. agy,claude,codex or 1,2,3): ' ;;
    install.prompt.default_roles) printf '%s' 'Default role assignment: host=%s, planner=%s, auditor=%s' ;;
    install.prompt.single_agent_notice) printf '%s' '[INFO] Single-agent mode (%s): planner/auditor will run in isolated fresh read-only sessions (no session resume).' ;;
    install.prompt.role_host) printf '%s' 'Role host [%s]: ' ;;
    install.prompt.role_planner) printf '%s' 'Role planner [%s]: ' ;;
    install.prompt.role_auditor) printf '%s' 'Role auditor [%s]: ' ;;
    install.prompt.role_reviewer) printf '%s' 'Role reviewer [%s, Enter for default]: ' ;;
    install.prompt.available_skills) printf '%s' 'Available skills: %s' ;;
    install.prompt.select_skills) printf '%s' 'Skills to install [%s]: ' ;;
    install.prompt.enable_rag) printf '%s' 'Enable ai-harness RAG integration? [y/N]: ' ;;
    install.prompt.rag_root) printf '%s' 'RAG harness root path [%s]: ' ;;
    install.prompt.rag_db) printf '%s' 'RAG SQLite database path (optional, Enter for CLI mode): ' ;;
    install.prompt.rag_db_detected) printf '%s' 'Detected RAG SQLite database [%s] (Enter to use, "none" or "-" for CLI mode): ' ;;
    install.prompt.rag_db_hint) printf '%s' 'Tip: Enter an absolute index.sqlite path to auto-register read-only MCP; press Enter for CLI mode if none exists or per-project DBs are used.' ;;
    install.prompt.conflict_backup) printf '%s' 'Existing file conflicts detected. Automatically back up old files and continue installation? [y/N]: ' ;;

    install.rag.cloning) printf '%s' 'Cloning ai-harness from %s to %s...' ;;
    install.rag.clone_dry_run) printf '%s' '[DRY-RUN] git clone -- %s %s' ;;
    install.rag.clone_failed) printf '%s' 'Error: failed to clone ai-harness from %s to %s' ;;
    install.rag.harness_missing) printf '%s' 'Error: ai-harness files missing under %s (expected setup/rag-lib/rag_mcp.py and setup/rag-lib/teamwork/tw_adapter.py)' ;;
    install.rag.cli_fallback) printf '%s' '[INFO] RAG for %s uses CLI mode (no MCP config file written).' ;;
    install.rag.status_header) printf '%s' 'RAG integration:' ;;
    install.ac.status_header) printf '%s' 'agent-context integration:' ;;
    install.ac.status_index_hint) printf '%s' '  Hint: Index is not clean or could not be verified; run agent-context reconcile or rebuild manually (read-only check).' ;;
    install.ac.empty_flag) printf '%s' 'Error: %s cannot be empty' ;;
    install.ac.invalid_path) printf '%s' 'Error: invalid value for %s: %s' ;;
    install.ac.missing_root) printf '%s' 'Error: --ac-python, --ac-config-dir, and --ac-local-config require --ac-root (or existing ac_root in roles.conf)' ;;

    install.conflict.rerun_hint) printf '%s' 'Hint: Re-run with --backup to rename conflicting files and continue: %s' ;;

    install.legacy_cleanup.dry_run_remove) printf '%s' '[DRY-RUN] remove legacy symlink %s -> %s' ;;
    install.legacy_cleanup.removed) printf '%s' '[OK] removed legacy symlink %s' ;;
    install.legacy_cleanup.skip_unsafe) printf '%s' '[WARN] skipped legacy skills cleanup: unsafe or symlinked path (%s)' ;;

    install.next.header) printf '%s' 'Next steps:' ;;
    install.next.status) printf '%s' '  Check status: ./install.sh --status' ;;
    install.next.rag_cli_intro) printf '%s' '  RAG is in CLI mode (suitable when no DB exists yet or each project uses a separate DB).' ;;
    install.next.rag_cli_index) printf '%s' '  Build an index: python3 %s rebuild --db %s ...' ;;
    install.next.rag_cli_upgrade) printf '%s' '  Upgrade to MCP mode later: %s' ;;
    install.next.rag_mcp_done) printf '%s' '  Registered read-only ai-harness-rag MCP server for: %s' ;;
    install.next.ac_mcp_done) printf '%s' '  Registered read-only agent-context MCP server for: %s' ;;
    install.next.rag_mcp_restart) printf '%s' '  Restart those agents to load the MCP server.' ;;

    uninstall.usage.header) printf '%s' 'Usage: %s [OPTIONS]' ;;
    uninstall.usage.desc1) printf '%s' 'Safely uninstall workflow skill symlinks pointing to this repository.' ;;
    uninstall.usage.desc2) printf '%s' 'Runs in preview (dry-run) mode by default until --yes is provided.' ;;
    uninstall.usage.options_title) printf '%s' 'Options:' ;;
    uninstall.usage.opt_home) printf '%s' '  --home <dir>      Override home directory for config and skills' ;;
    uninstall.usage.opt_project_dir) printf '%s' '  --project-dir <dir>  Uninstall project-local skills and config under <dir>' ;;
    uninstall.usage.opt_config) printf '%s' '  --config <path>   Override roles.conf path' ;;
    uninstall.usage.opt_yes) printf '%s' '  --yes             Execute removal (without this flag, only previews actions)' ;;
    uninstall.usage.opt_purge_config) printf '%s' '  --purge-config    Also remove the validated roles.conf (requires --yes to execute)' ;;
    uninstall.usage.opt_dry_run) printf '%s' '  --dry-run         Preview planned actions without removing anything (default)' ;;
    uninstall.usage.opt_help) printf '%s' '  -h, --help        Show this help message' ;;

    dispatch.usage.header) printf '%s' 'Usage: wf-dispatch.sh [OPTIONS]' ;;
    dispatch.usage.desc) printf '%s' 'Dispatch a workflow role in strict read-only isolation mode.' ;;
    dispatch.usage.options_title) printf '%s' 'Options:' ;;
    dispatch.usage.opt_role) printf '%s' '  --role <planner|auditor|reviewer>   Target role (required)' ;;
    dispatch.usage.opt_workdir) printf '%s' '  --workdir <dir>                     Target working directory (required)' ;;
    dispatch.usage.opt_prompt_file) printf '%s' '  --prompt-file <f>                   Prompt file path (required)' ;;
    dispatch.usage.opt_output) printf '%s' '  --output <f>                        Output file path (required)' ;;
    dispatch.usage.opt_agent) printf '%s' '  --agent <id>                        Override configured agent ID' ;;
    dispatch.usage.opt_tier) printf '%s' '  --tier <high|default|fast|lite>     Relative reasoning tier' ;;
    dispatch.usage.opt_model) printf '%s' '  --model <m>                         Explicit model override' ;;
    dispatch.usage.opt_config) printf '%s' '  --config <path>                     Override roles.conf path' ;;
    dispatch.usage.opt_isolation) printf '%s' '  --isolation <mode>                  Isolation mode (auto|external-cli|host-subtask)' ;;
    dispatch.usage.opt_rag_db) printf '%s' '  --rag-db <path>                     Override RAG SQLite database path' ;;
    dispatch.usage.opt_rag_harness_root) printf '%s' '  --rag-harness-root <dir>            Override ai-harness root directory' ;;
    dispatch.usage.opt_dry_run) printf '%s' '  --dry-run                           Preview dispatch command without executing' ;;
    dispatch.usage.opt_help) printf '%s' '  -h, --help                          Show this help message' ;;

    dispatch.rag.missing_harness_warn) printf '%s' 'Warning: RAG harness files missing under %s; degrading without RAG injection' ;;

    reviewer.usage.header) printf '%s' 'Usage: invoke-reviewer.sh [OPTIONS]' ;;
    reviewer.usage.desc) printf '%s' 'Invoke the independent read-only reviewer for git-branch-workflow.' ;;
    reviewer.usage.options_title) printf '%s' 'Options:' ;;
    reviewer.usage.opt_workdir) printf '%s' '  --workdir <dir>                     Target git worktree directory (required)' ;;
    reviewer.usage.opt_base_sha) printf '%s' '  --base-sha <sha>                    Base commit SHA (or use --diff-range)' ;;
    reviewer.usage.opt_review_sha) printf '%s' '  --review-sha <sha>                  Target commit SHA to review' ;;
    reviewer.usage.opt_diff_range) printf '%s' '  --diff-range <base..head>           Commit diff range instead of separate SHAs' ;;
    reviewer.usage.opt_topic) printf '%s' '  --topic <topic>                     Workflow topic name (required)' ;;
    reviewer.usage.opt_phase) printf '%s' '  --phase <pN>                        Phase label, e.g. p1 (required)' ;;
    reviewer.usage.opt_round) printf '%s' '  --round <M>                         Review round number (required)' ;;
    reviewer.usage.opt_output) printf '%s' '  --output <review.md>                Review report output file (required)' ;;
    reviewer.usage.opt_handoff) printf '%s' '  --handoff <handoff.md>              Optional handoff record path' ;;
    reviewer.usage.opt_extra_instruction) printf '%s' '  --extra-instruction <text>          Optional extra review instruction' ;;
    reviewer.usage.opt_agent) printf '%s' '  --agent <id>                        Override configured reviewer agent ID' ;;
    reviewer.usage.opt_tier) printf '%s' '  --tier <high|default|fast|lite>     Relative reasoning tier' ;;
    reviewer.usage.opt_model) printf '%s' '  --model <model>                     Explicit model override' ;;
    reviewer.usage.opt_config) printf '%s' '  --config <path>                     Override roles.conf path' ;;
    reviewer.usage.opt_dry_run) printf '%s' '  --dry-run                           Preview dispatch without invoking reviewer' ;;
    reviewer.usage.opt_help) printf '%s' '  -h, --help                          Show this help message' ;;

    planner.usage.header) printf '%s' 'Usage: invoke-planner.sh [OPTIONS]' ;;
    planner.usage.desc) printf '%s' 'Invoke the read-only planner to generate a milestones plan for teamwork-workflow.' ;;
    planner.usage.options_title) printf '%s' 'Options:' ;;
    planner.usage.opt_workdir) printf '%s' '  --workdir <dir>                     Target working directory (required)' ;;
    planner.usage.opt_request) printf '%s' '  --request <request.md>              Request specification file (required)' ;;
    planner.usage.opt_output) printf '%s' '  --output <milestones.md>            Output milestones file (required)' ;;
    planner.usage.opt_finalize_candidate) printf '%s' '  --finalize-candidate <file>         Normalize/verify and publish host-subtask candidate to --output' ;;
    planner.usage.opt_context) printf '%s' '  --context <context-map.md>          Optional codebase context map file' ;;
    planner.usage.opt_research) printf '%s' '  --research <research-synthesis.md> Optional pre-planning research synthesis file' ;;
    planner.usage.opt_inline_budget) printf '%s' '  --inline-budget <bytes>             Max inline prompt budget in bytes (default: 16384, 0 disables)' ;;
    planner.usage.opt_model) printf '%s' '  --model <model>                     Explicit model override' ;;
    planner.usage.opt_agent) printf '%s' '  --agent <id>                        Override configured planner agent ID' ;;
    planner.usage.opt_tier) printf '%s' '  --tier <tier>                       Relative reasoning tier' ;;
    planner.usage.opt_config) printf '%s' '  --config <path>                     Override roles.conf path' ;;
    planner.usage.opt_rag_db) printf '%s' '  --rag-db <path>                     Override RAG SQLite database path' ;;
    planner.usage.opt_rag_harness_root) printf '%s' '  --rag-harness-root <dir>            Override ai-harness root directory' ;;
    planner.usage.opt_dry_run) printf '%s' '  --dry-run                           Preview dispatch without invoking planner' ;;
    planner.usage.opt_help) printf '%s' '  -h, --help                          Show this help message' ;;
    planner.usage.exit_codes_title) printf '%s' 'Exit codes:' ;;
    planner.usage.exit_6) printf '%s' '  6                                   Planner returned Need-Clarification (skipped milestones check)' ;;

    auditor.usage.header) printf '%s' 'Usage: invoke-auditor.sh [OPTIONS]' ;;
    auditor.usage.desc) printf '%s' 'Invoke the independent read-only auditor for teamwork-workflow.' ;;
    auditor.usage.options_title) printf '%s' 'Options:' ;;
    auditor.usage.opt_mode) printf '%s' '  --mode <plan|milestone|final>       Audit mode (required)' ;;
    auditor.usage.opt_workdir) printf '%s' '  --workdir <dir>                     Target working directory (required)' ;;
    auditor.usage.opt_request) printf '%s' '  --request <request.md>              Request specification file (required)' ;;
    auditor.usage.opt_milestones) printf '%s' '  --milestones <milestones.md>        Milestones plan file (required)' ;;
    auditor.usage.opt_output) printf '%s' '  --output <audit.md>                 Output audit report file (required)' ;;
    auditor.usage.opt_finalize_candidate) printf '%s' '  --finalize-candidate <file>         Verify and publish host-subtask candidate to --output' ;;
    auditor.usage.opt_milestone) printf '%s' '  --milestone <M1>                    Milestone ID (required for milestone mode)' ;;
    auditor.usage.opt_round) printf '%s' '  --round <1>                         Audit round (required for milestone mode)' ;;
    auditor.usage.opt_confirm_round) printf '%s' '  --confirm-round                     Enable 3C confirmation-round scope' ;;
    auditor.usage.opt_confirm_scope) printf '%s' '  --confirm-scope <diff-range-or-file> Diff range or file for 3C confirm round' ;;
    auditor.usage.opt_checklist) printf '%s' '  --checklist <audit-checklist.md>    Override audit checklist path' ;;
    auditor.usage.opt_slice) printf '%s' '  --slice <slice.md>                  Optional milestone slice file' ;;
    auditor.usage.opt_review_pack) printf '%s' '  --review-pack <review-pack.md>      Optional factual review pack file' ;;
    auditor.usage.opt_prev_audit) printf '%s' '  --prev-audit <audit.md>             Optional previous-round audit report' ;;
    auditor.usage.opt_inline_budget) printf '%s' '  --inline-budget <bytes>             Max inline prompt budget in bytes (default: 8192, 0 disables)' ;;
    auditor.usage.opt_model) printf '%s' '  --model <model>                     Explicit model override' ;;
    auditor.usage.opt_agent) printf '%s' '  --agent <id>                        Override configured auditor agent ID' ;;
    auditor.usage.opt_tier) printf '%s' '  --tier <tier>                       Relative reasoning tier' ;;
    auditor.usage.opt_config) printf '%s' '  --config <path>                     Override roles.conf path' ;;
    auditor.usage.opt_rag_db) printf '%s' '  --rag-db <path>                     Override RAG SQLite database path' ;;
    auditor.usage.opt_rag_harness_root) printf '%s' '  --rag-harness-root <dir>            Override ai-harness root directory' ;;
    auditor.usage.opt_dry_run) printf '%s' '  --dry-run                           Preview dispatch without invoking auditor' ;;
    auditor.usage.opt_help) printf '%s' '  -h, --help                          Show this help message' ;;

    neutrality.usage.header) printf '%s' 'Usage: check-agent-neutrality.sh [--ci] [--root <dir>] [--only <scope>]' ;;
    neutrality.usage.options_title) printf '%s' 'Options:' ;;
    neutrality.usage.opt_ci_1) printf '%s' '  --ci              CI mode: reject symlinks for config files and target files,' ;;
    neutrality.usage.opt_ci_2) printf '%s' '                    and reject missing target files.' ;;
    neutrality.usage.opt_root) printf '%s' '  --root <dir>      Target root directory to scan (default: repo root).' ;;
    neutrality.usage.opt_only_1) printf '%s' '  --only <scope>    Only scan target paths matching <scope> or <scope>/*.' ;;
    neutrality.usage.opt_only_2) printf '%s' '                    Exits non-zero if no target matches <scope>.' ;;
    neutrality.usage.opt_help) printf '%s' '  -h, --help        Show this help message.' ;;

    doc_gate.usage.header) printf '%s' 'Usage: doc-size-gate.sh [--staged | --ci] [--repo <dir>] [--config <relpath>]' ;;
    doc_gate.usage.modes_title) printf '%s' 'Modes:' ;;
    doc_gate.usage.mode_staged_1) printf '%s' '  --staged          Pre-commit mode (default): check staged blobs in git index.' ;;
    doc_gate.usage.mode_staged_2) printf '%s' '                    Reads limits from HEAD:<config> first (fallback: index/worktree).' ;;
    doc_gate.usage.mode_staged_3) printf '%s' '                    Allows already-oversized files if staged size <= HEAD size.' ;;
    doc_gate.usage.mode_ci_1) printf '%s' '  --ci              CI mode: check working tree files against <config>.' ;;
    doc_gate.usage.mode_ci_2) printf '%s' '                    Rejects symlinks and missing files.' ;;
    doc_gate.usage.options_title) printf '%s' 'Options:' ;;
    doc_gate.usage.opt_repo) printf '%s' '  --repo <dir>      Target git repository directory (default: current repo).' ;;
    doc_gate.usage.opt_config) printf '%s' '  --config <path>   Relative path to limits config (default: workflow-qa/doc-size-limits.conf).' ;;
    doc_gate.usage.opt_help) printf '%s' '  -h, --help        Show this help message.' ;;

    swarm.usage.header) printf '%s' 'Usage: invoke-swarm.sh [OPTIONS]' ;;
    swarm.usage.desc) printf '%s' 'Dispatch read-only research subtasks in bounded parallel and optionally synthesize research-synthesis.md.' ;;
    swarm.usage.options_title) printf '%s' 'Options:' ;;
    swarm.usage.opt_workdir) printf '%s' '  --workdir <dir>                   Target working directory (required)' ;;
    swarm.usage.opt_tasks) printf '%s' '  --tasks <file>                    Task list file (plain text or JSON, required)' ;;
    swarm.usage.opt_output_dir) printf '%s' '  --output-dir <dir>                Directory for task-<id>.md subreports (required)' ;;
    swarm.usage.opt_output) printf '%s' '  --output <file>                   Synthesized research-synthesis.md output (required with --synthesize-only)' ;;
    swarm.usage.opt_max_parallel) printf '%s' '  --max-parallel <N>                Max concurrent subtasks (positive integer, default: 3)' ;;
    swarm.usage.opt_tier) printf '%s' '  --tier <high|default|fast|lite>   Relative reasoning tier (default: fast)' ;;
    swarm.usage.opt_role) printf '%s' '  --role <planner|auditor|reviewer> Readonly dispatcher role (default: planner)' ;;
    swarm.usage.opt_agent) printf '%s' '  --agent <id>                      Override configured agent ID' ;;
    swarm.usage.opt_model) printf '%s' '  --model <m>                       Explicit model override' ;;
    swarm.usage.opt_config) printf '%s' '  --config <path>                   Override roles.conf path' ;;
    swarm.usage.opt_rag_db) printf '%s' '  --rag-db <path>                   Override RAG SQLite database path' ;;
    swarm.usage.opt_rag_harness_root) printf '%s' '  --rag-harness-root <dir>          Override ai-harness root directory' ;;
    swarm.usage.opt_synthesize_only) printf '%s' '  --synthesize-only                 Skip dispatch; synthesize existing task-<id>.md reports into --output' ;;
    swarm.usage.opt_dry_run) printf '%s' '  --dry-run                         Preview parsed tasks and dispatch commands without creating files' ;;
    swarm.usage.opt_help) printf '%s' '  -h, --help                        Show this help message' ;;

    *) return 1 ;;
  esac
  return 0
}
