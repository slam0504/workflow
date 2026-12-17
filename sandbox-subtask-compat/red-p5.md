# 紅燈證據：sandbox-subtask-compat-p5（M4.5 回應 Final Audit）

- **紅燈 commit SHA**：`c6246b1535b8ac83f1fcc3d72bde089b361c0c7b`
- **階段**：`Phase: sandbox-subtask-compat-p5`
- **指令**：`PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -m unittest discover -s tests -p 'test_sandbox_subtask_compat_p5_bdd.py' -v`
- **結束碼**：`1`（3 tests, 3 failures, 0 errors）

## 實測紅燈輸出

```text
test_auditor_host_subtask_finalize_candidate_preserves_rejected_and_publishes_valid (test_sandbox_subtask_compat_p5_bdd.SandboxSubtaskCompatP5HostSubtaskTests) ... FAIL
test_install_project_copy_does_not_delete_preexisting_unrelated_pycache_and_help_lists_finalize (test_sandbox_subtask_compat_p5_bdd.SandboxSubtaskCompatP5HostSubtaskTests) ... FAIL
test_planner_host_subtask_retains_candidate_and_finalizes_h1_rejected_and_clarification (test_sandbox_subtask_compat_p5_bdd.SandboxSubtaskCompatP5HostSubtaskTests) ... FAIL

======================================================================
FAIL: test_auditor_host_subtask_finalize_candidate_preserves_rejected_and_publishes_valid (test_sandbox_subtask_compat_p5_bdd.SandboxSubtaskCompatP5HostSubtaskTests)
----------------------------------------------------------------------
Traceback (most recent call last):
  File "/Users/eason/playground/workflow-p5/tests/test_sandbox_subtask_compat_p5_bdd.py", line 375, in test_auditor_host_subtask_finalize_candidate_preserves_rejected_and_publishes_valid
    self.assertIn("--finalize-candidate", p_host.stderr)
AssertionError: '--finalize-candidate' not found in '[HOST-SUBTASK] agent: claude\n[HOST-SUBTASK] isolation: host-subtask\n[HOST-SUBTASK] workdir: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp09z9xayc/workdir\n[HOST-SUBTASK] prompt-file: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp09z9xayc/out/.audit.md.prompt.ByZ1lE\n[HOST-SUBTASK] output: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp09z9xayc/out/audit.md.pending.WQKqJI\nNotice: isolation=host-subtask for agent "claude". 需由 host 開獨立唯讀子任務執行（不得於同一實作對話自我審查），並將結果寫入上述 output 路徑。\n[HOST-SUBTASK] Auditor prompt retained at: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp09z9xayc/out/.audit.md.prompt.ByZ1lE\n[HOST-SUBTASK] Target audit output: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp09z9xayc/out/audit.md.pending.WQKqJI\n[HOST-SUBTASK] After host runs the independent readonly subtask and writes /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp09z9xayc/out/audit.md.pending.WQKqJI, verify with:\n  bash /Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/check-artifacts.sh audit /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp09z9xayc/out/audit.md.pending.WQKqJI && mv /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp09z9xayc/out/audit.md.pending.WQKqJI /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp09z9xayc/out/audit.md\n'

======================================================================
FAIL: test_install_project_copy_does_not_delete_preexisting_unrelated_pycache_and_help_lists_finalize (test_sandbox_subtask_compat_p5_bdd.SandboxSubtaskCompatP5HostSubtaskTests)
----------------------------------------------------------------------
Traceback (most recent call last):
  File "/Users/eason/playground/workflow-p5/tests/test_sandbox_subtask_compat_p5_bdd.py", line 472, in test_install_project_copy_does_not_delete_preexisting_unrelated_pycache_and_help_lists_finalize
    self.assertTrue(
AssertionError: False is not true : preexisting unrelated pycache file was deleted: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp1jlahw3p/proj/.workflow/custom-tool/__pycache__/keep.cpython-39.pyc

======================================================================
FAIL: test_planner_host_subtask_retains_candidate_and_finalizes_h1_rejected_and_clarification (test_sandbox_subtask_compat_p5_bdd.SandboxSubtaskCompatP5HostSubtaskTests)
----------------------------------------------------------------------
Traceback (most recent call last):
  File "/Users/eason/playground/workflow-p5/tests/test_sandbox_subtask_compat_p5_bdd.py", line 170, in test_planner_host_subtask_retains_candidate_and_finalizes_h1_rejected_and_clarification
    self.assertEqual(
AssertionError: 0 != 1 : expected exactly 1 pending candidate, got []
stderr:
[HOST-SUBTASK] agent: claude
[HOST-SUBTASK] isolation: host-subtask
[HOST-SUBTASK] workdir: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp5rvauldb/workdir
[HOST-SUBTASK] prompt-file: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp5rvauldb/out/.milestones.md.prompt.c1fyai
[HOST-SUBTASK] output: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp5rvauldb/out/milestones.md.pending.jWBJJn
Notice: isolation=host-subtask for agent "claude". 需由 host 開獨立唯讀子任務執行（不得於同一實作對話自我審查），並將結果寫入上述 output 路徑。
[HOST-SUBTASK] Planner prompt retained at: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp5rvauldb/out/.milestones.md.prompt.c1fyai
[HOST-SUBTASK] Target milestones output: /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp5rvauldb/out/milestones.md
[HOST-SUBTASK] After host runs the independent readonly subtask and writes /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp5rvauldb/out/milestones.md, verify with:
  bash /Users/eason/playground/workflow-p5/teamwork-workflow/skill/scripts/check-artifacts.sh milestones /var/folders/g7/mwrh_j4n30b_xvx_dn62ydw80000gn/T/tmp5rvauldb/out/milestones.md


----------------------------------------------------------------------
Ran 3 tests in 1.752s

FAILED (failures=3)
```
