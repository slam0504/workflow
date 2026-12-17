#!/usr/bin/env bash
# Traditional Chinese (zh-TW) locale catalog for workflow CLI tools
# Compatible with macOS /bin/bash 3.2 and ShellCheck -S warning

wf_locale_lookup_zh_TW() {
  case "${1:-}" in
    install.usage.header) printf '%s' '用法：%s [選項]' ;;
    install.usage.options_title) printf '%s' '選項：' ;;
    install.usage.opt_agents) printf '%s' '  --agents <csv>       逗號分隔的 Agent ID（例如 agy,claude,codex）' ;;
    install.usage.opt_host) printf '%s' '  --host <id>          指定 host 角色的 Agent ID' ;;
    install.usage.opt_planner) printf '%s' '  --planner <id>       指定 planner 角色的 Agent ID' ;;
    install.usage.opt_auditor) printf '%s' '  --auditor <id>       指定 auditor 角色的 Agent ID' ;;
    install.usage.opt_reviewer) printf '%s' '  --reviewer <id>      可選，指定 reviewer 角色的 Agent ID（預設同 auditor）' ;;
    install.usage.opt_skills) printf '%s' '  --skills <csv>       逗號分隔要安裝的 Skill（預設：%s）' ;;
    install.usage.opt_home) printf '%s' '  --home <dir>         覆寫設定檔與 Skill 的 home 目錄' ;;
    install.usage.opt_project_dir) printf '%s' '  --project-dir <dir>  將 Skill 與 roles.conf 安裝至指定專案目錄 <dir>' ;;
    install.usage.opt_copy) printf '%s' '  --copy               複製自給式 workflow 執行期至 <project-dir>/.workflow（需搭配 --project-dir）' ;;
    install.usage.opt_isolation) printf '%s' '  --isolation <mode>   設定 roles.conf 預設隔離模式（auto|external-cli|host-subtask）' ;;
    install.usage.opt_config) printf '%s' '  --config <path>      覆寫 roles.conf 路徑' ;;
    install.usage.opt_non_interactive) printf '%s' '  --non-interactive    非互動模式，不讀取標準輸入提示（需搭配 --agents）' ;;
    install.usage.opt_dry_run) printf '%s' '  --dry-run            僅預覽預計變更，不實際寫入檔案' ;;
    install.usage.opt_backup) printf '%s' '  --backup             遇到衝突時將既有目標重新命名為 <target>.bak.<epoch>' ;;
    install.usage.opt_status) printf '%s' '  --status             顯示目前安裝設定與符號連結狀態' ;;
    install.usage.opt_with_rag) printf '%s' '  --with-rag <path>    啟用 ai-harness RAG 整合（指定 <path> 路徑）' ;;
    install.usage.opt_rag_db) printf '%s' '  --rag-db <path>      SQLite RAG 資料庫路徑（需搭配 --with-rag）' ;;
    install.usage.opt_rag_repo_url) printf '%s' '  --rag-repo-url <url> 覆寫自動 clone 使用的 ai-harness git 儲存庫 URL' ;;
    install.usage.opt_ac_root) printf '%s' '  --ac-root <path>     啟用 agent-context 本機記憶整合（指定 <path> 路徑）' ;;
    install.usage.opt_ac_python) printf '%s' '  --ac-python <path>   agent-context 使用的 Python >=3.13 直譯器路徑（需搭配 --ac-root）' ;;
    install.usage.opt_ac_config_dir) printf '%s' '  --ac-config-dir <path> 可選，agent-context 設定目錄路徑（需搭配 --ac-root）' ;;
    install.usage.opt_ac_local_config) printf '%s' '  --ac-local-config <path> 可選，agent-context 本機設定檔路徑（需搭配 --ac-root）' ;;
    install.usage.opt_help) printf '%s' '  -h, --help           顯示此說明訊息' ;;

    install.prompt.available_agents) printf '%s' '可用的 AI Agent：' ;;
    install.prompt.cli_found) printf '%s' '已安裝' ;;
    install.prompt.cli_not_found) printf '%s' '未安裝' ;;
    install.prompt.select_agents) printf '%s' '請選擇要使用的 Agent（逗號分隔 ID 或編號，例如 agy,claude,codex 或 1,2,3）：' ;;
    install.prompt.default_roles) printf '%s' '預設角色分配：host=%s、planner=%s、auditor=%s' ;;
    install.prompt.single_agent_notice) printf '%s' '[INFO] 單一 Agent 模式（%s）：planner／auditor 將在獨立全新唯讀工作階段執行（禁止續接原對話）。' ;;
    install.prompt.role_host) printf '%s' 'host 角色 [%s]：' ;;
    install.prompt.role_planner) printf '%s' 'planner 角色 [%s]：' ;;
    install.prompt.role_auditor) printf '%s' 'auditor 角色 [%s]：' ;;
    install.prompt.role_reviewer) printf '%s' 'reviewer 角色 [%s，按 Enter 使用預設]：' ;;
    install.prompt.available_skills) printf '%s' '可用的 Skill：%s' ;;
    install.prompt.select_skills) printf '%s' '要安裝的 Skill [%s]：' ;;
    install.prompt.enable_rag) printf '%s' '是否啟用 ai-harness RAG 整合？[y/N]：' ;;
    install.prompt.rag_root) printf '%s' 'RAG harness 根目錄路徑 [%s]：' ;;
    install.prompt.rag_db) printf '%s' 'RAG SQLite 資料庫路徑（選填，按 Enter 使用 CLI 模式）：' ;;
    install.prompt.rag_db_detected) printf '%s' '偵測到 RAG SQLite 資料庫 [%s]（按 Enter 沿用，輸入 "none" 或 "-" 改用 CLI 模式）：' ;;
    install.prompt.rag_db_hint) printf '%s' '說明：若有固定的 index.sqlite 請填寫絕對路徑以自動註冊唯讀 MCP；若尚無資料庫或各專案分開使用，直接按 Enter 改走 CLI 模式。' ;;
    install.prompt.conflict_backup) printf '%s' '偵測到既有檔案衝突，是否自動備份舊檔並繼續安裝？[y/N]：' ;;

    install.rag.cloning) printf '%s' '正在從 %s clone ai-harness 至 %s…' ;;
    install.rag.clone_dry_run) printf '%s' '[DRY-RUN] git clone -- %s %s' ;;
    install.rag.clone_failed) printf '%s' '錯誤：無法從 %s clone ai-harness 至 %s' ;;
    install.rag.harness_missing) printf '%s' '錯誤：%s 下缺少 ai-harness 必要檔案（預期存在 setup/rag-lib/rag_mcp.py 與 setup/rag-lib/teamwork/tw_adapter.py）' ;;
    install.rag.cli_fallback) printf '%s' '[INFO] %s 的 RAG 使用 CLI 模式（不寫入 MCP 設定檔）。' ;;
    install.rag.status_header) printf '%s' 'RAG 整合狀態：' ;;
    install.ac.status_header) printf '%s' 'agent-context 整合狀態：' ;;
    install.ac.status_index_hint) printf '%s' '  提示：索引非 clean 或無法判定；請手動執行 agent-context reconcile 或 rebuild（唯讀檢查不會自動寫入）。' ;;
    install.ac.empty_flag) printf '%s' '錯誤：%s 不可為空' ;;
    install.ac.invalid_path) printf '%s' '錯誤：%s 的值無效：%s' ;;
    install.ac.missing_root) printf '%s' '錯誤：設定 --ac-python、--ac-config-dir 或 --ac-local-config 時必須提供 --ac-root（或既有 roles.conf 已設 ac_root）' ;;

    install.conflict.rerun_hint) printf '%s' '提示：若要使用 --backup 自動備份舊檔並繼續安裝，請重跑：%s' ;;

    install.legacy_cleanup.dry_run_remove) printf '%s' '[DRY-RUN] 移除舊路徑符號連結 %s -> %s' ;;
    install.legacy_cleanup.removed) printf '%s' '[OK] 已移除舊路徑符號連結 %s' ;;
    install.legacy_cleanup.skip_unsafe) printf '%s' '[WARN] 已跳過舊路徑技能清理：路徑不安全或包含符號連結（%s）' ;;

    install.next.header) printf '%s' '下一步：' ;;
    install.next.status) printf '%s' '  檢查狀態：./install.sh --status' ;;
    install.next.rag_cli_intro) printf '%s' '  RAG 目前為 CLI 模式（適合尚無資料庫或各專案分開建立索引的情境）。' ;;
    install.next.rag_cli_index) printf '%s' '  建立索引範例：python3 %s rebuild --db %s ...' ;;
    install.next.rag_cli_upgrade) printf '%s' '  之後升級為 MCP 模式：%s' ;;
    install.next.rag_mcp_done) printf '%s' '  已為以下 Agent 註冊唯讀 ai-harness-rag MCP Server：%s' ;;
    install.next.ac_mcp_done) printf '%s' '  已為以下 Agent 註冊唯讀 agent-context MCP Server：%s' ;;
    install.next.rag_mcp_restart) printf '%s' '  請重新啟動上述 Agent 以載入 MCP Server。' ;;

    uninstall.usage.header) printf '%s' '用法：%s [選項]' ;;
    uninstall.usage.desc1) printf '%s' '安全卸載指向本儲存庫的工作流 Skill 符號連結。' ;;
    uninstall.usage.desc2) printf '%s' '預設以預覽（dry-run）模式執行，直到傳入 --yes 才會實際移除。' ;;
    uninstall.usage.options_title) printf '%s' '選項：' ;;
    uninstall.usage.opt_home) printf '%s' '  --home <dir>      覆寫設定檔與 Skill 的 home 目錄' ;;
    uninstall.usage.opt_project_dir) printf '%s' '  --project-dir <dir>  卸載指定專案目錄下的專案級 Skill 與設定' ;;
    uninstall.usage.opt_config) printf '%s' '  --config <path>   覆寫 roles.conf 路徑' ;;
    uninstall.usage.opt_yes) printf '%s' '  --yes             實際執行移除（未指定時僅預覽動作）' ;;
    uninstall.usage.opt_purge_config) printf '%s' '  --purge-config    一併移除已驗證的 roles.conf（需搭配 --yes 才會執行）' ;;
    uninstall.usage.opt_dry_run) printf '%s' '  --dry-run         僅預覽預計動作，不移除任何檔案（預設）' ;;
    uninstall.usage.opt_help) printf '%s' '  -h, --help        顯示此說明訊息' ;;

    dispatch.usage.header) printf '%s' '用法：wf-dispatch.sh [選項]' ;;
    dispatch.usage.desc) printf '%s' '以嚴格唯讀隔離模式調度指定的工作流角色。' ;;
    dispatch.usage.options_title) printf '%s' '選項：' ;;
    dispatch.usage.opt_role) printf '%s' '  --role <planner|auditor|reviewer>   目標角色（必填）' ;;
    dispatch.usage.opt_workdir) printf '%s' '  --workdir <dir>                     目標工作目錄（必填）' ;;
    dispatch.usage.opt_prompt_file) printf '%s' '  --prompt-file <f>                   Prompt 檔案路徑（必填）' ;;
    dispatch.usage.opt_output) printf '%s' '  --output <f>                        輸出檔案路徑（必填）' ;;
    dispatch.usage.opt_agent) printf '%s' '  --agent <id>                        覆寫設定的 Agent ID' ;;
    dispatch.usage.opt_tier) printf '%s' '  --tier <high|default|fast|lite>     相對模型等級' ;;
    dispatch.usage.opt_model) printf '%s' '  --model <m>                         明確指定模型名稱' ;;
    dispatch.usage.opt_config) printf '%s' '  --config <path>                     覆寫 roles.conf 路徑' ;;
    dispatch.usage.opt_isolation) printf '%s' '  --isolation <mode>                  隔離模式（auto|external-cli|host-subtask）' ;;
    dispatch.usage.opt_rag_db) printf '%s' '  --rag-db <path>                     覆寫 RAG SQLite 資料庫路徑' ;;
    dispatch.usage.opt_rag_harness_root) printf '%s' '  --rag-harness-root <dir>            覆寫 ai-harness 根目錄路徑' ;;
    dispatch.usage.opt_dry_run) printf '%s' '  --dry-run                           預覽調度指令而不實際執行' ;;
    dispatch.usage.opt_help) printf '%s' '  -h, --help                          顯示此說明訊息' ;;

    dispatch.rag.missing_harness_warn) printf '%s' '警告：%s 下缺少 RAG harness 檔案，將降級執行（不注入 RAG 指引）' ;;

    reviewer.usage.header) printf '%s' '用法：invoke-reviewer.sh [選項]' ;;
    reviewer.usage.desc) printf '%s' '呼叫 git-branch-workflow 的獨立唯讀審查者（reviewer）。' ;;
    reviewer.usage.options_title) printf '%s' '選項：' ;;
    reviewer.usage.opt_workdir) printf '%s' '  --workdir <dir>                     目標 git worktree 目錄（必填）' ;;
    reviewer.usage.opt_base_sha) printf '%s' '  --base-sha <sha>                    基準 commit SHA（或改用 --diff-range）' ;;
    reviewer.usage.opt_review_sha) printf '%s' '  --review-sha <sha>                  待審查 commit SHA' ;;
    reviewer.usage.opt_diff_range) printf '%s' '  --diff-range <base..head>           以差異區間取代個別 SHA' ;;
    reviewer.usage.opt_topic) printf '%s' '  --topic <topic>                     工作流主題名稱（必填）' ;;
    reviewer.usage.opt_phase) printf '%s' '  --phase <pN>                        階段標籤，例如 p1（必填）' ;;
    reviewer.usage.opt_round) printf '%s' '  --round <M>                         審查輪次編號（必填）' ;;
    reviewer.usage.opt_output) printf '%s' '  --output <review.md>                審查報告輸出檔案（必填）' ;;
    reviewer.usage.opt_handoff) printf '%s' '  --handoff <handoff.md>              可選，交接紀錄檔案路徑' ;;
    reviewer.usage.opt_extra_instruction) printf '%s' '  --extra-instruction <text>          可選，補充審查指示文字' ;;
    reviewer.usage.opt_agent) printf '%s' '  --agent <id>                        覆寫設定的 reviewer Agent ID' ;;
    reviewer.usage.opt_tier) printf '%s' '  --tier <high|default|fast|lite>     相對模型等級' ;;
    reviewer.usage.opt_model) printf '%s' '  --model <model>                     明確指定模型名稱' ;;
    reviewer.usage.opt_config) printf '%s' '  --config <path>                     覆寫 roles.conf 路徑' ;;
    reviewer.usage.opt_dry_run) printf '%s' '  --dry-run                           僅預覽調度而不實際呼叫審查者' ;;
    reviewer.usage.opt_help) printf '%s' '  -h, --help                          顯示此說明訊息' ;;

    planner.usage.header) printf '%s' '用法：invoke-planner.sh [選項]' ;;
    planner.usage.desc) printf '%s' '呼叫 teamwork-workflow 的唯讀規劃者（planner）產出里程碑規劃書。' ;;
    planner.usage.options_title) printf '%s' '選項：' ;;
    planner.usage.opt_workdir) printf '%s' '  --workdir <dir>                     目標工作目錄（必填）' ;;
    planner.usage.opt_request) printf '%s' '  --request <request.md>              需求規格檔案（必填）' ;;
    planner.usage.opt_output) printf '%s' '  --output <milestones.md>            里程碑輸出檔案（必填）' ;;
    planner.usage.opt_finalize_candidate) printf '%s' '  --finalize-candidate <file>         正規化／驗證 host-subtask 候選檔並發布至 --output' ;;
    planner.usage.opt_context) printf '%s' '  --context <context-map.md>          可選，程式碼庫現況盤點檔案' ;;
    planner.usage.opt_research) printf '%s' '  --research <research-synthesis.md> 可選，前置平行調研彙整報告檔案' ;;
    planner.usage.opt_inline_budget) printf '%s' '  --inline-budget <bytes>             安全內嵌檔案的位元組預算上限（預設：16384，0 表示不內嵌）' ;;
    planner.usage.opt_model) printf '%s' '  --model <model>                     明確指定模型名稱' ;;
    planner.usage.opt_agent) printf '%s' '  --agent <id>                        覆寫設定的 planner Agent ID' ;;
    planner.usage.opt_tier) printf '%s' '  --tier <tier>                       相對模型等級' ;;
    planner.usage.opt_config) printf '%s' '  --config <path>                     覆寫 roles.conf 路徑' ;;
    planner.usage.opt_rag_db) printf '%s' '  --rag-db <path>                     覆寫 RAG SQLite 資料庫路徑' ;;
    planner.usage.opt_rag_harness_root) printf '%s' '  --rag-harness-root <dir>            覆寫 ai-harness 根目錄路徑' ;;
    planner.usage.opt_dry_run) printf '%s' '  --dry-run                           僅預覽調度而不實際呼叫規劃者' ;;
    planner.usage.opt_help) printf '%s' '  -h, --help                          顯示此說明訊息' ;;
    planner.usage.exit_codes_title) printf '%s' '結束碼：' ;;
    planner.usage.exit_6) printf '%s' '  6                                   規劃者回傳 Need-Clarification（已跳過 milestones 驗證）' ;;

    auditor.usage.header) printf '%s' '用法：invoke-auditor.sh [選項]' ;;
    auditor.usage.desc) printf '%s' '呼叫 teamwork-workflow 的獨立唯讀審計者（auditor）。' ;;
    auditor.usage.options_title) printf '%s' '選項：' ;;
    auditor.usage.opt_mode) printf '%s' '  --mode <plan|milestone|final>       審計模式（必填）' ;;
    auditor.usage.opt_workdir) printf '%s' '  --workdir <dir>                     目標工作目錄（必填）' ;;
    auditor.usage.opt_request) printf '%s' '  --request <request.md>              需求規格檔案（必填）' ;;
    auditor.usage.opt_milestones) printf '%s' '  --milestones <milestones.md>        里程碑規劃檔案（必填）' ;;
    auditor.usage.opt_output) printf '%s' '  --output <audit.md>                 審計報告輸出檔案（必填）' ;;
    auditor.usage.opt_finalize_candidate) printf '%s' '  --finalize-candidate <file>         驗證 host-subtask 候選檔並發布至 --output' ;;
    auditor.usage.opt_milestone) printf '%s' '  --milestone <M1>                    里程碑 ID（milestone 模式必填）' ;;
    auditor.usage.opt_round) printf '%s' '  --round <1>                         審計輪次（milestone 模式必填）' ;;
    auditor.usage.opt_confirm_round) printf '%s' '  --confirm-round                     啟用 3C 確認輪審計範圍' ;;
    auditor.usage.opt_confirm_scope) printf '%s' '  --confirm-scope <diff-range-or-file> 3C 確認輪的 diff 區間或檔案範圍' ;;
    auditor.usage.opt_checklist) printf '%s' '  --checklist <audit-checklist.md>    覆寫審計檢查清單路徑' ;;
    auditor.usage.opt_slice) printf '%s' '  --slice <slice.md>                  可選，單一里程碑切片檔案' ;;
    auditor.usage.opt_review_pack) printf '%s' '  --review-pack <review-pack.md>      可選，純事實審查包檔案' ;;
    auditor.usage.opt_prev_audit) printf '%s' '  --prev-audit <audit.md>             可選，前一輪審計報告檔案' ;;
    auditor.usage.opt_inline_budget) printf '%s' '  --inline-budget <bytes>             安全內嵌檔案的位元組預算上限（預設：8192，0 表示不內嵌）' ;;
    auditor.usage.opt_model) printf '%s' '  --model <model>                     明確指定模型名稱' ;;
    auditor.usage.opt_agent) printf '%s' '  --agent <id>                        覆寫設定的 auditor Agent ID' ;;
    auditor.usage.opt_tier) printf '%s' '  --tier <tier>                       相對模型等級' ;;
    auditor.usage.opt_config) printf '%s' '  --config <path>                     覆寫 roles.conf 路徑' ;;
    auditor.usage.opt_rag_db) printf '%s' '  --rag-db <path>                     覆寫 RAG SQLite 資料庫路徑' ;;
    auditor.usage.opt_rag_harness_root) printf '%s' '  --rag-harness-root <dir>            覆寫 ai-harness 根目錄路徑' ;;
    auditor.usage.opt_dry_run) printf '%s' '  --dry-run                           僅預覽調度而不實際呼叫審計者' ;;
    auditor.usage.opt_help) printf '%s' '  -h, --help                          顯示此說明訊息' ;;

    neutrality.usage.header) printf '%s' '用法：check-agent-neutrality.sh [--ci] [--root <dir>] [--only <scope>]' ;;
    neutrality.usage.options_title) printf '%s' '選項：' ;;
    neutrality.usage.opt_ci_1) printf '%s' '  --ci              CI 模式：拒絕設定檔與目標檔為符號連結，' ;;
    neutrality.usage.opt_ci_2) printf '%s' '                    並拒絕遺失的目標檔案。' ;;
    neutrality.usage.opt_root) printf '%s' '  --root <dir>      指定要掃描的根目錄（預設：repo 根目錄）。' ;;
    neutrality.usage.opt_only_1) printf '%s' '  --only <scope>    僅掃描符合 <scope> 或 <scope>/* 的目標路徑。' ;;
    neutrality.usage.opt_only_2) printf '%s' '                    若無目標符合 <scope> 則回傳非 0。' ;;
    neutrality.usage.opt_help) printf '%s' '  -h, --help        顯示此說明訊息。' ;;

    doc_gate.usage.header) printf '%s' '用法：doc-size-gate.sh [--staged | --ci] [--repo <dir>] [--config <relpath>]' ;;
    doc_gate.usage.modes_title) printf '%s' '模式：' ;;
    doc_gate.usage.mode_staged_1) printf '%s' '  --staged          Pre-commit 模式（預設）：檢查 git 暫存區的 blob。' ;;
    doc_gate.usage.mode_staged_2) printf '%s' '                    優先讀取 HEAD:<config> 的上限（找不到則退回暫存區／工作目錄）。' ;;
    doc_gate.usage.mode_staged_3) printf '%s' '                    若檔案原已超限且暫存大小 <= HEAD 大小則允許通過。' ;;
    doc_gate.usage.mode_ci_1) printf '%s' '  --ci              CI 模式：依 <config> 檢查工作目錄中的檔案。' ;;
    doc_gate.usage.mode_ci_2) printf '%s' '                    拒絕符號連結與不存在的檔案。' ;;
    doc_gate.usage.options_title) printf '%s' '選項：' ;;
    doc_gate.usage.opt_repo) printf '%s' '  --repo <dir>      指定目標 git 儲存庫目錄（預設：目前 repo）。' ;;
    doc_gate.usage.opt_config) printf '%s' '  --config <path>   大小上限設定檔的相對路徑（預設：workflow-qa/doc-size-limits.conf）。' ;;
    doc_gate.usage.opt_help) printf '%s' '  -h, --help        顯示此說明訊息。' ;;

    swarm.usage.header) printf '%s' '用法：invoke-swarm.sh [選項]' ;;
    swarm.usage.desc) printf '%s' '以嚴格唯讀受控並行模式派發前置探勘子任務，並可選彙整為 research-synthesis.md。' ;;
    swarm.usage.options_title) printf '%s' '選項：' ;;
    swarm.usage.opt_workdir) printf '%s' '  --workdir <dir>                   目標工作目錄（必填）' ;;
    swarm.usage.opt_tasks) printf '%s' '  --tasks <file>                    任務清單檔案（純文字或 JSON，必填）' ;;
    swarm.usage.opt_output_dir) printf '%s' '  --output-dir <dir>                各子任務報告 task-<id>.md 輸出目錄（必填）' ;;
    swarm.usage.opt_output) printf '%s' '  --output <file>                   彙整報告 research-synthesis.md 輸出路徑（--synthesize-only 模式下必填）' ;;
    swarm.usage.opt_max_parallel) printf '%s' '  --max-parallel <N>                最大同時並行子任務數（正整數，預設：3）' ;;
    swarm.usage.opt_tier) printf '%s' '  --tier <high|default|fast|lite>   相對模型等級（預設：fast）' ;;
    swarm.usage.opt_role) printf '%s' '  --role <planner|auditor|reviewer> 唯讀調度角色（預設：planner）' ;;
    swarm.usage.opt_agent) printf '%s' '  --agent <id>                      覆寫設定的 Agent ID' ;;
    swarm.usage.opt_model) printf '%s' '  --model <m>                       明確指定模型名稱' ;;
    swarm.usage.opt_config) printf '%s' '  --config <path>                   覆寫 roles.conf 路徑' ;;
    swarm.usage.opt_rag_db) printf '%s' '  --rag-db <path>                   覆寫 RAG SQLite 資料庫路徑' ;;
    swarm.usage.opt_rag_harness_root) printf '%s' '  --rag-harness-root <dir>          覆寫 ai-harness 根目錄路徑' ;;
    swarm.usage.opt_synthesize_only) printf '%s' '  --synthesize-only                 跳過派發，直接彙整既有 task-<id>.md 報告為 --output' ;;
    swarm.usage.opt_dry_run) printf '%s' '  --dry-run                         僅預覽解析任務與調度指令，不建立任何檔案或目錄' ;;
    swarm.usage.opt_help) printf '%s' '  -h, --help                        顯示此說明訊息' ;;

    *) return 1 ;;
  esac
  return 0
}
