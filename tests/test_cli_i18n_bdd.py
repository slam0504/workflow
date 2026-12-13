#!/usr/bin/env python3
"""BDD acceptance tests for CLI i18n (docs/acceptance/cli-i18n.md)."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Dict, List, Optional
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent
I18N_LIB = REPO_ROOT / "lib" / "i18n.sh"

CLI_SCRIPTS = [
    ("install.sh", ["--agents", "--non-interactive", "--dry-run", "--status"]),
    ("uninstall.sh", ["--yes", "--purge-config", "--dry-run"]),
    ("lib/wf-dispatch.sh", ["--role", "--workdir", "--prompt-file", "--output"]),
    (
        "git-branch-workflow/skill/scripts/invoke-reviewer.sh",
        ["--workdir", "--topic", "--phase", "--output"],
    ),
    (
        "teamwork-workflow/skill/scripts/invoke-planner.sh",
        ["--workdir", "--request", "--output"],
    ),
    (
        "teamwork-workflow/skill/scripts/invoke-auditor.sh",
        ["--mode", "--workdir", "--request", "--milestones", "--output"],
    ),
    ("workflow-qa/check-agent-neutrality.sh", ["--ci", "--root", "--only"]),
    ("workflow-qa/doc-size-gate.sh", ["--staged", "--ci", "--repo", "--config"]),
]


def record_data_source(case_id: str, test_id: str, mode: str, detail: str) -> None:
    """Append a data-source usage record to $AC_RUN_DIR/data-sources.jsonl if set."""
    run_dir = os.environ.get("AC_RUN_DIR")
    if not run_dir:
        return
    row = {"case": case_id, "test": test_id, "mode": mode, "detail": detail}
    with (Path(run_dir) / "data-sources.jsonl").open(
        "a", encoding="utf-8", newline="\n"
    ) as f:
        f.write(json.dumps(row, ensure_ascii=False) + "\n")


def _clean_env(overrides: Optional[Dict[str, str]] = None) -> Dict[str, str]:
    """Build a subprocess environment free of ambient locale or home overrides."""
    env = os.environ.copy()
    for key in (
        "WORKFLOW_LANG",
        "LC_ALL",
        "LC_MESSAGES",
        "LANG",
        "WORKFLOW_LOCALES_DIR",
        "WORKFLOW_HOME",
        "WORKFLOW_CONFIG",
        "XDG_CONFIG_HOME",
        "WORKFLOW_AGENTS_DIR",
    ):
        env.pop(key, None)
    for k in list(env):
        if k.startswith("WORKFLOW_SKILLS_DIR_"):
            env.pop(k, None)
    if overrides:
        env.update(overrides)
    return env


def _bash_bin() -> str:
    """Return /bin/bash on POSIX when present, otherwise resolve bash from PATH."""
    if os.name != "nt" and os.path.exists("/bin/bash"):
        return "/bin/bash"
    return shutil.which("bash") or "/bin/bash"


def _run_bash_snippet(
    snippet: str, env_overrides: Optional[Dict[str, str]] = None
) -> subprocess.CompletedProcess:
    """Run a /bin/bash snippet with clean locale env inside REPO_ROOT."""
    return subprocess.run(
        [_bash_bin(), "-c", snippet],
        cwd=str(REPO_ROOT),
        env=_clean_env(env_overrides),
        capture_output=True,
        text=True,
        check=False,
    )


def _run_cli(
    rel_path: str,
    args: List[str],
    env_overrides: Optional[Dict[str, str]] = None,
    stdin_text: Optional[str] = None,
) -> subprocess.CompletedProcess:
    """Run a repository bash CLI script via /bin/bash."""
    return subprocess.run(
        [_bash_bin(), str(REPO_ROOT / rel_path), *args],
        cwd=str(REPO_ROOT),
        env=_clean_env(env_overrides),
        input=stdin_text,
        capture_output=True,
        text=True,
        check=False,
    )


class CliI18nBddTests(unittest.TestCase):
    """BDD acceptance test suite for CLI i18n."""

    def _test_id(self) -> str:
        return f"test_cli_i18n_bdd.CliI18nBddTests::{self._testMethodName}"

    def test_I18N_S01_1_lang_detection_priority(self) -> None:
        record_data_source(
            "I18N_S01_1",
            self._test_id(),
            "fake",
            "subprocess /bin/bash sourcing lib/i18n.sh with locale env vars",
        )
        cases = [
            (
                {
                    "LANG": "en_US.UTF-8",
                    "LC_MESSAGES": "en_US.UTF-8",
                    "LC_ALL": "en_US.UTF-8",
                    "WORKFLOW_LANG": "zh-TW",
                },
                "zh-TW",
            ),
            (
                {"LANG": "zh_TW.UTF-8", "LC_ALL": "en_US.UTF-8"},
                "en",
            ),
            (
                {"LANG": "zh_TW.UTF-8", "LC_MESSAGES": "en_US.UTF-8"},
                "en",
            ),
            (
                {
                    "LANG": "zh_TW.UTF-8",
                    "LC_MESSAGES": "zh_TW.UTF-8",
                    "LC_ALL": "C",
                },
                "en",
            ),
        ]
        for env_map, expected in cases:
            res = _run_bash_snippet(
                f'source "{I18N_LIB}" && wf_detect_lang', env_map
            )
            self.assertEqual(res.returncode, 0, f"env={env_map}: {res.stderr}")
            # AC-ASSERT: I18N_S01_1 wf_detect_lang respects WORKFLOW_LANG > LC_ALL > LC_MESSAGES > LANG priority
            self.assertEqual(res.stdout.strip(), expected, f"env={env_map}")

    def test_I18N_S01_2_zh_tw_variant_normalization(self) -> None:
        record_data_source(
            "I18N_S01_2",
            self._test_id(),
            "fake",
            "subprocess /bin/bash calling wf_detect_lang with zh variants",
        )
        variants = ["zh_TW.UTF-8", "zh_HK.UTF-8", "zh_MO", "zh-Hant", "zh-TW", "zh"]
        for val in variants:
            res = _run_bash_snippet(
                f'source "{I18N_LIB}" && wf_detect_lang',
                {"LANG": val},
            )
            self.assertEqual(res.returncode, 0, f"lang={val}: {res.stderr}")
            # AC-ASSERT: I18N_S01_2 zh variants normalize to zh-TW
            self.assertEqual(res.stdout.strip(), "zh-TW", f"lang={val}")

    def test_I18N_S01_3_en_c_posix_empty_fallback(self) -> None:
        record_data_source(
            "I18N_S01_3",
            self._test_id(),
            "fake",
            "subprocess /bin/bash calling wf_detect_lang with en/C/POSIX/unset env",
        )
        env_cases = [
            {"LANG": "en_US.UTF-8"},
            {"LANG": "C"},
            {"LANG": "C.UTF-8"},
            {"LANG": "POSIX"},
            {},
        ]
        for env_map in env_cases:
            res = _run_bash_snippet(
                f'source "{I18N_LIB}" && wf_detect_lang',
                env_map,
            )
            self.assertEqual(res.returncode, 0, f"env={env_map}: {res.stderr}")
            # AC-ASSERT: I18N_S01_3 en, C, POSIX, and empty locale env fall back to en
            self.assertEqual(res.stdout.strip(), "en", f"env={env_map}")

    def test_I18N_S01_4_unknown_locale_fallback(self) -> None:
        record_data_source(
            "I18N_S01_4",
            self._test_id(),
            "fake",
            "subprocess /bin/bash calling wf_detect_lang with WORKFLOW_LANG=fr_FR.UTF-8",
        )
        res = _run_bash_snippet(
            f'source "{I18N_LIB}" && wf_detect_lang',
            {"WORKFLOW_LANG": "fr_FR.UTF-8"},
        )
        self.assertEqual(res.returncode, 0, res.stderr)
        # AC-ASSERT: I18N_S01_4 unknown locale fr_FR.UTF-8 safely falls back to en
        self.assertEqual(res.stdout.strip(), "en")

    def test_I18N_S02_1_wf_msg_formatting_and_locales(self) -> None:
        record_data_source(
            "I18N_S02_1",
            self._test_id(),
            "fake",
            "subprocess /bin/bash calling wf_msg and wf_msgln for zh-TW and en",
        )
        res_zh = _run_bash_snippet(
            f'source "{I18N_LIB}" && wf_msg install.usage.header demo && printf "|" && wf_msgln install.usage.options_title',
            {"WORKFLOW_LANG": "zh-TW"},
        )
        self.assertEqual(res_zh.returncode, 0, res_zh.stderr)
        # AC-ASSERT: I18N_S02_1 zh-TW wf_msg formats placeholder and wf_msgln adds trailing newline
        self.assertEqual(res_zh.stdout, "用法：demo [選項]|選項：\n")

        res_en = _run_bash_snippet(
            f'source "{I18N_LIB}" && wf_msg install.usage.header demo && printf "|" && wf_msgln install.usage.options_title',
            {"WORKFLOW_LANG": "en"},
        )
        self.assertEqual(res_en.returncode, 0, res_en.stderr)
        # AC-ASSERT: I18N_S02_1 en wf_msg formats placeholder and wf_msgln adds trailing newline
        self.assertEqual(res_en.stdout, "Usage: demo [OPTIONS]|Options:\n")

    def test_I18N_S02_2_missing_key_fallback_to_en(self) -> None:
        record_data_source(
            "I18N_S02_2",
            self._test_id(),
            "fake",
            "temporary WORKFLOW_LOCALES_DIR with partial locale file testing en fallback",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            partial_file = Path(tmpdir) / "partial.sh"
            partial_file.write_bytes(
                (
                    "wf_locale_lookup_partial() {\n"
                    '  case "$1" in\n'
                    '    install.usage.header) printf \'%s\' \'Partial: %s\'; return 0 ;;\n'
                    "    *) return 1 ;;\n"
                    "  esac\n"
                    "}\n"
                ).encode("utf-8")
            )
            res = _run_bash_snippet(
                f'source "{I18N_LIB}" && wf_msg install.usage.header demo && printf "|" && wf_msg install.usage.options_title',
                {"WORKFLOW_LOCALES_DIR": tmpdir, "WORKFLOW_LANG": "partial"},
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            # AC-ASSERT: I18N_S02_2 missing key in active locale falls back to en without error
            self.assertEqual(res.stdout, "Partial: demo|Options:")

    def test_I18N_S02_3_unsafe_locale_rejected(self) -> None:
        record_data_source(
            "I18N_S02_3",
            self._test_id(),
            "fake",
            "temporary dir with marker-writing evil.sh checking unsafe locale rejection",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            base = Path(tmpdir)
            locales_dir = base / "locales"
            locales_dir.mkdir()
            marker = base / "pwned.marker"
            evil_sh = base / "evil.sh"
            evil_sh.write_bytes(f'touch "{marker}"\n'.encode("utf-8"))

            unsafe_values = [
                "../evil",
                str(base / "evil"),
                "zh;id",
                f"$(touch {marker})",
            ]
            for val in unsafe_values:
                res = _run_bash_snippet(
                    f'source "{I18N_LIB}" && wf_detect_lang && wf_msg install.usage.header demo',
                    {"WORKFLOW_LOCALES_DIR": str(locales_dir), "WORKFLOW_LANG": val},
                )
                self.assertEqual(res.returncode, 0, f"locale={val!r}: {res.stderr}")
                # AC-ASSERT: I18N_S02_3 unsafe locale is rejected without executing external file and falls back to en
                self.assertFalse(marker.exists(), f"marker created for locale={val!r}")
                self.assertEqual(res.stdout, "en\nUsage: demo [OPTIONS]", f"locale={val!r}")

    def test_I18N_S03_1_cli_help_zh_tw(self) -> None:
        record_data_source(
            "I18N_S03_1",
            self._test_id(),
            "fake",
            "subprocess /bin/bash executing --help on 8 main CLIs with WORKFLOW_LANG=zh-TW",
        )
        for rel_path, flags in CLI_SCRIPTS:
            res = _run_cli(rel_path, ["--help"], {"WORKFLOW_LANG": "zh-TW"})
            self.assertEqual(res.returncode, 0, f"{rel_path}: {res.stderr}")
            # AC-ASSERT: I18N_S03_1 zh-TW --help outputs Traditional Chinese usage without English Usage header
            self.assertIn("用法", res.stdout, rel_path)
            self.assertNotIn("Usage:", res.stdout, rel_path)
            for flag in flags:
                self.assertIn(flag, res.stdout, f"{rel_path} missing {flag}")

    def test_I18N_S03_2_cli_help_en(self) -> None:
        record_data_source(
            "I18N_S03_2",
            self._test_id(),
            "fake",
            "subprocess /bin/bash executing --help on 8 main CLIs with WORKFLOW_LANG=en overriding zh-TW",
        )
        # Verify zh-TW ambient LANG would localize without WORKFLOW_LANG=en override.
        zh_baseline = _run_cli("install.sh", ["--help"], {"LANG": "zh_TW.UTF-8"})
        self.assertEqual(zh_baseline.returncode, 0, zh_baseline.stderr)
        # AC-ASSERT: I18N_S03_2 ambient LANG=zh_TW.UTF-8 activates zh-TW before WORKFLOW_LANG=en overrides it
        self.assertIn("用法", zh_baseline.stdout)

        for rel_path, flags in CLI_SCRIPTS:
            res = _run_cli(
                rel_path,
                ["--help"],
                {"LANG": "zh_TW.UTF-8", "WORKFLOW_LANG": "en"},
            )
            self.assertEqual(res.returncode, 0, f"{rel_path}: {res.stderr}")
            # AC-ASSERT: I18N_S03_2 WORKFLOW_LANG=en outputs English Usage without zh-TW residue
            self.assertIn("Usage:", res.stdout, rel_path)
            self.assertNotIn("用法", res.stdout, rel_path)
            for flag in flags:
                self.assertIn(flag, res.stdout, f"{rel_path} missing {flag}")

    def test_I18N_S03_3_unknown_option_stderr_zh_tw(self) -> None:
        record_data_source(
            "I18N_S03_3",
            self._test_id(),
            "fake",
            "subprocess /bin/bash passing --unknown-opt with WORKFLOW_LANG=zh-TW",
        )
        for rel_path in ("install.sh", "uninstall.sh", "lib/wf-dispatch.sh"):
            res = _run_cli(
                rel_path, ["--unknown-opt"], {"WORKFLOW_LANG": "zh-TW"}
            )
            # AC-ASSERT: I18N_S03_3 unknown option exits non-zero and writes localized usage to stderr
            self.assertNotEqual(res.returncode, 0, rel_path)
            self.assertIn("用法", res.stderr, rel_path)

    def test_I18N_S04_1_interactive_install_zh_tw(self) -> None:
        record_data_source(
            "I18N_S04_1",
            self._test_id(),
            "fake",
            "isolated temp --home running interactive install.sh via stdin under LANG=zh_TW.UTF-8",
        )
        with tempfile.TemporaryDirectory() as tmp_home, tempfile.TemporaryDirectory() as sentinel_dir:
            sentinel_cfg = Path(sentinel_dir) / "outside-roles.conf"
            with mock.patch.dict(os.environ, {"WORKFLOW_CONFIG": str(sentinel_cfg)}):
                res = _run_cli(
                    "install.sh",
                    ["--home", tmp_home],
                    env_overrides={"LANG": "zh_TW.UTF-8"},
                    stdin_text="claude\n\n\n\n\n\n",
                )
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertFalse(
                sentinel_cfg.exists(),
                f"external WORKFLOW_CONFIG leaked outside tmp_home: {sentinel_cfg}",
            )
            # AC-ASSERT: I18N_S04_1 interactive install under LANG=zh_TW.UTF-8 emits zh-TW prompts and writes config/symlinks
            self.assertIn("可用", res.stdout)
            self.assertIn("選擇", res.stdout)
            self.assertIn("預設", res.stdout)
            self.assertTrue("唯讀" in res.stdout or "隔離" in res.stdout)
            self.assertTrue("Skill" in res.stdout or "技能" in res.stdout)

            roles_conf = Path(tmp_home) / ".config" / "workflow" / "roles.conf"
            self.assertTrue(roles_conf.is_file(), f"missing {roles_conf}")
            skills_dir = Path(tmp_home) / ".claude" / "skills"
            for skill in ("teamwork-workflow", "git-branch-workflow", "bdd-acceptance"):
                skill_link = skills_dir / skill
                self.assertTrue(
                    skill_link.is_symlink()
                    or (hasattr(os.path, "isjunction") and os.path.isjunction(skill_link)),
                    f"missing symlink for {skill}",
                )

    def test_I18N_S04_2_en_override_and_machine_compat(self) -> None:
        record_data_source(
            "I18N_S04_2",
            self._test_id(),
            "fake",
            "isolated temp --home directories verifying WORKFLOW_LANG=en override and machine keywords",
        )
        with tempfile.TemporaryDirectory() as tmp_home_en:
            res_en = _run_cli(
                "install.sh",
                ["--home", tmp_home_en],
                env_overrides={"LANG": "zh_TW.UTF-8", "WORKFLOW_LANG": "en"},
                stdin_text="claude\n\n\n\n\n\n",
            )
            self.assertEqual(res_en.returncode, 0, res_en.stderr)
            # AC-ASSERT: I18N_S04_2 WORKFLOW_LANG=en overrides LANG=zh_TW.UTF-8 for English interactive prompts
            self.assertIn("Available AI agents", res_en.stdout)
            self.assertIn("Select agents", res_en.stdout)
            self.assertIn("Default role assignment", res_en.stdout)
            self.assertTrue("isolated" in res_en.stdout or "read-only" in res_en.stdout)

        with tempfile.TemporaryDirectory() as tmp_home2:
            env_zh = {"WORKFLOW_LANG": "zh-TW"}
            res_dry = _run_cli(
                "install.sh",
                ["--non-interactive", "--agents", "claude", "--home", tmp_home2, "--dry-run"],
                env_overrides=env_zh,
            )
            self.assertEqual(res_dry.returncode, 0, res_dry.stderr)
            self.assertIn("[DRY-RUN]", res_dry.stdout)

            res_inst = _run_cli(
                "install.sh",
                ["--non-interactive", "--agents", "claude", "--home", tmp_home2],
                env_overrides=env_zh,
            )
            self.assertEqual(res_inst.returncode, 0, res_inst.stderr)

            res_status = _run_cli(
                "install.sh",
                ["--status", "--home", tmp_home2],
                env_overrides=env_zh,
            )
            self.assertEqual(res_status.returncode, 0, res_status.stderr)
            # AC-ASSERT: I18N_S04_2 install --status and uninstall preview preserve machine-parsed keywords under zh-TW
            self.assertIn("claude/teamwork-workflow:", res_status.stdout)
            self.assertIn("ok", res_status.stdout)

            res_uninst = _run_cli(
                "uninstall.sh",
                ["--home", tmp_home2],
                env_overrides=env_zh,
            )
            self.assertEqual(res_uninst.returncode, 0, res_uninst.stderr)
            self.assertIn("DRY-RUN", res_uninst.stdout)
            self.assertIn("with --yes", res_uninst.stdout)

    def test_I18N_S05_1_custom_locales_dir_ja(self) -> None:
        record_data_source(
            "I18N_S05_1",
            self._test_id(),
            "fake",
            "temporary WORKFLOW_LOCALES_DIR with ja.sh tested via lib/i18n.sh and install.sh --help",
        )
        with tempfile.TemporaryDirectory() as tmpdir:
            ja_file = Path(tmpdir) / "ja.sh"
            ja_file.write_bytes(
                (
                    "wf_locale_lookup_ja() {\n"
                    '  case "$1" in\n'
                    "    install.usage.header) printf '%s' '使い方: %s [オプション]'; return 0 ;;\n"
                    "    *) return 1 ;;\n"
                    "  esac\n"
                    "}\n"
                ).encode("utf-8")
            )
            env_ja = {"WORKFLOW_LOCALES_DIR": tmpdir, "WORKFLOW_LANG": "ja"}

            res_lib = _run_bash_snippet(
                f'source "{I18N_LIB}" && wf_msg install.usage.header demo && printf "|" && wf_msg install.usage.options_title',
                env_ja,
            )
            self.assertEqual(res_lib.returncode, 0, res_lib.stderr)
            # AC-ASSERT: I18N_S05_1 custom ja.sh translates defined keys and falls back to en for missing keys
            self.assertEqual(res_lib.stdout, "使い方: demo [オプション]|Options:")

            res_cli = _run_cli("install.sh", ["--help"], env_ja)
            self.assertEqual(res_cli.returncode, 0, res_cli.stderr)
            self.assertIn("使い方:", res_cli.stdout)
            self.assertIn("Options:", res_cli.stdout)

    def test_I18N_S05_2_readme_and_neutrality_gate(self) -> None:
        record_data_source(
            "I18N_S05_2",
            self._test_id(),
            "fake",
            "reading repo README.md and running workflow-qa/check-agent-neutrality.sh --ci",
        )
        readme_text = (REPO_ROOT / "README.md").read_text(encoding="utf-8")
        # AC-ASSERT: I18N_S05_2 README.md documents CLI i18n env vars, zh-TW, and locales/ extension
        for token in ("WORKFLOW_LANG", "LC_ALL", "LC_MESSAGES", "LANG", "zh-TW", "locales/"):
            self.assertIn(token, readme_text)

        res = _run_cli("workflow-qa/check-agent-neutrality.sh", ["--ci"])
        # AC-ASSERT: I18N_S05_2 agent neutrality gate passes with exit 0
        self.assertEqual(res.returncode, 0, res.stdout + "\n" + res.stderr)

    def test_I18N_legacy_cleanup_bilingual_and_tokens(self) -> None:
        cases = [
            (
                "install.legacy_cleanup.dry_run_remove",
                ["/tmp/a", "/tmp/b"],
                "[DRY-RUN]",
                "舊路徑",
            ),
            (
                "install.legacy_cleanup.removed",
                ["/tmp/a"],
                "[OK]",
                "舊路徑",
            ),
            (
                "install.legacy_cleanup.skip_unsafe",
                ["/tmp/a"],
                "[WARN]",
                "舊路徑",
            ),
        ]
        for key, args, token, zh_fragment in cases:
            quoted_args = " ".join(f'"{a}"' for a in args)
            res_en = _run_bash_snippet(
                f'source "{I18N_LIB}" && wf_msg "{key}" {quoted_args}',
                {"WORKFLOW_LANG": "en"},
            )
            self.assertEqual(res_en.returncode, 0, res_en.stderr)
            self.assertNotEqual(res_en.stdout, key, f"missing en key: {key}")
            self.assertIn(token, res_en.stdout, f"en key {key} missing token {token}")

            res_zh = _run_bash_snippet(
                f'source "{I18N_LIB}" && wf_msg "{key}" {quoted_args}',
                {"WORKFLOW_LANG": "zh-TW"},
            )
            self.assertEqual(res_zh.returncode, 0, res_zh.stderr)
            self.assertNotEqual(res_zh.stdout, key, f"missing zh-TW key: {key}")
            self.assertNotEqual(res_zh.stdout, res_en.stdout, f"zh-TW key {key} not localized")
            self.assertIn(token, res_zh.stdout, f"zh-TW key {key} missing token {token}")
            self.assertIn(zh_fragment, res_zh.stdout, f"zh-TW key {key} missing {zh_fragment}")

        with tempfile.TemporaryDirectory() as tmp_home:
            legacy_dir = Path(tmp_home) / ".gemini" / "config" / "skills"
            legacy_dir.mkdir(parents=True, exist_ok=True)
            legacy_link = legacy_dir / "teamwork-workflow"
            legacy_link.symlink_to(REPO_ROOT / "teamwork-workflow" / "skill")

            res_dry_zh = _run_cli(
                "install.sh",
                ["--non-interactive", "--dry-run", "--agents", "agy", "--home", tmp_home],
                env_overrides={"WORKFLOW_LANG": "zh-TW"},
            )
            self.assertEqual(res_dry_zh.returncode, 0, res_dry_zh.stderr)
            self.assertIn("[DRY-RUN]", res_dry_zh.stdout)
            self.assertIn("舊路徑", res_dry_zh.stdout)
            self.assertTrue(legacy_link.is_symlink(), "dry-run must not delete legacy symlink")

            res_real_zh = _run_cli(
                "install.sh",
                ["--non-interactive", "--agents", "agy", "--home", tmp_home],
                env_overrides={"WORKFLOW_LANG": "zh-TW"},
            )
            self.assertEqual(res_real_zh.returncode, 0, res_real_zh.stderr)
            self.assertIn("[OK]", res_real_zh.stdout)
            self.assertIn("舊路徑", res_real_zh.stdout)
            self.assertFalse(legacy_link.exists() or legacy_link.is_symlink())

    def test_I18N_uninstall_legacy_cleanup_bilingual_and_tokens(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_home:
            res_inst = _run_cli(
                "install.sh",
                ["--non-interactive", "--agents", "agy", "--home", tmp_home],
                env_overrides={"WORKFLOW_LANG": "en"},
            )
            self.assertEqual(res_inst.returncode, 0, res_inst.stderr)

            legacy_dir = Path(tmp_home) / ".gemini" / "config" / "skills"
            legacy_dir.mkdir(parents=True, exist_ok=True)
            legacy_link = legacy_dir / "teamwork-workflow"
            legacy_link.symlink_to(REPO_ROOT / "teamwork-workflow" / "skill")

            res_prev_zh = _run_cli(
                "uninstall.sh",
                ["--home", tmp_home],
                env_overrides={"WORKFLOW_LANG": "zh-TW"},
            )
            self.assertEqual(res_prev_zh.returncode, 0, res_prev_zh.stderr)
            self.assertIn("[DRY-RUN]", res_prev_zh.stdout)
            self.assertIn("DRY-RUN", res_prev_zh.stdout)
            self.assertIn("with --yes", res_prev_zh.stdout)
            self.assertIn("舊路徑", res_prev_zh.stdout)
            self.assertTrue(legacy_link.is_symlink(), "preview must not delete legacy symlink")

            res_prev_en = _run_cli(
                "uninstall.sh",
                ["--home", tmp_home],
                env_overrides={"WORKFLOW_LANG": "en"},
            )
            self.assertEqual(res_prev_en.returncode, 0, res_prev_en.stderr)
            self.assertIn("[DRY-RUN]", res_prev_en.stdout)
            self.assertIn("legacy symlink", res_prev_en.stdout)
            self.assertIn("with --yes", res_prev_en.stdout)
            self.assertTrue(legacy_link.is_symlink(), "en preview must not delete legacy symlink")

            res_exec_zh = _run_cli(
                "uninstall.sh",
                ["--yes", "--home", tmp_home],
                env_overrides={"WORKFLOW_LANG": "zh-TW"},
            )
            self.assertEqual(res_exec_zh.returncode, 0, res_exec_zh.stderr)
            self.assertIn("[OK]", res_exec_zh.stdout)
            self.assertIn("舊路徑", res_exec_zh.stdout)
            self.assertFalse(legacy_link.exists() or legacy_link.is_symlink())

        with tempfile.TemporaryDirectory() as tmp_home_en:
            res_inst_en = _run_cli(
                "install.sh",
                ["--non-interactive", "--agents", "agy", "--home", tmp_home_en],
                env_overrides={"WORKFLOW_LANG": "en"},
            )
            self.assertEqual(res_inst_en.returncode, 0, res_inst_en.stderr)

            legacy_dir_en = Path(tmp_home_en) / ".gemini" / "config" / "skills"
            legacy_dir_en.mkdir(parents=True, exist_ok=True)
            legacy_link_en = legacy_dir_en / "teamwork-workflow"
            legacy_link_en.symlink_to(REPO_ROOT / "teamwork-workflow" / "skill")

            res_exec_en = _run_cli(
                "uninstall.sh",
                ["--yes", "--home", tmp_home_en],
                env_overrides={"WORKFLOW_LANG": "en"},
            )
            self.assertEqual(res_exec_en.returncode, 0, res_exec_en.stderr)
            self.assertIn("[OK]", res_exec_en.stdout)
            self.assertIn("removed legacy symlink", res_exec_en.stdout)
            self.assertFalse(legacy_link_en.exists() or legacy_link_en.is_symlink())


if __name__ == "__main__":
    unittest.main()
