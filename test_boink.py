import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import boink


def bash(kind, command, out=None):
    return {"hook_event_name": kind, "tool_input": {"command": command}, "tool_response": {"stdout": out or "", "stderr": ""}}


class Moments(unittest.TestCase):
    def pick(self, event, state=None):
        found = boink.moment(event, {} if state is None else state)
        return found and found[0]

    def test_scary_commands(self):
        for c in ("git push --force", "git push -f origin main", "cd a && git push origin main --force", "rm -rf /", "rm -rf ~", "rm -r -f *", "git reset --hard HEAD~3", "git commit -m 'x' --no-verify"):
            self.assertEqual(self.pick(bash("PreToolUse", c)), "nope", c)

    def test_calm_commands(self):
        for c in ("git push", "git push --force-with-lease", "rm -rf node_modules", "rm -rf ./build", "rm file", "git commit -m 'never git push --force'", "echo \"rm -rf /\"", "cat <<'E'\ngit push --force\nE", "git push origin fix-f", "git reset --soft HEAD", "git push -q\nrm -f a.txt"):
            self.assertIsNone(self.pick(bash("PreToolUse", c)), c)

    def test_party_only_after_a_failure(self):
        s = {}
        self.assertIsNone(self.pick(bash("PostToolUse", "pytest -q", "5 passed"), s))
        self.assertIsNone(self.pick(bash("PostToolUseFailure", "pytest -q"), s))
        self.assertEqual(self.pick(bash("PostToolUse", "pytest -q", "5 passed"), s), "party")
        self.assertIsNone(self.pick(bash("PostToolUse", "pytest -q", "5 passed"), s))

    def test_a_pipe_hides_the_exit_code_but_not_the_words(self):
        s = {}
        got = [self.pick(bash("PostToolUse", "npm test | tail -3", "2 failed, 9 passed"), s) for _ in range(3)]
        self.assertEqual(got, [None, None, "sad"])
        self.assertEqual(self.pick(bash("PostToolUse", "npm test | tail -3", "0 failed, 11 passed"), s), "party")

    def test_piped_maven_failure_does_not_trigger_a_party(self):
        s = {"fails": 1}
        command = "mvn test | tail -5"
        self.assertIsNone(self.pick(bash("PostToolUse", command,
            "Tests run: 4, Failures: 1, Errors: 0, Skipped: 0"), s))
        self.assertEqual(s["fails"], 2)
        self.assertEqual(self.pick(bash("PostToolUse", command,
            "Tests run: 4, Failures: 0, Errors: 1, Skipped: 0"), s), "sad")
        self.assertEqual(s["fails"], 3)
        self.assertEqual(self.pick(bash("PostToolUse", command,
            "Tests run: 4, Failures: 0, Errors: 0, Skipped: 0"), s), "party")
        self.assertEqual(s["fails"], 0)

    def test_other_commands_do_not_count(self):
        s = {}
        for c in ("ls", "cat pytest.ini", "grep test a.py", "git commit -m 'pytest'"):
            self.pick(bash("PostToolUseFailure", c), s)
        self.assertEqual(s, {})

    def test_zero_tests_is_not_a_pass(self):
        s = {"fails": 1}
        self.assertEqual(self.pick(bash("PostToolUse", "pytest -k nothing | tail -1", "no tests ran in 0.01s"), s), "huh")
        self.assertEqual(s, {"fails": 1})

    def test_flattery_and_limit(self):
        self.assertEqual(self.pick({"hook_event_name": "Stop", "last_assistant_message": "You're absolutely right! I"}), "huh")
        self.assertIsNone(self.pick({"hook_event_name": "Stop", "last_assistant_message": "The left one, not the right."}))
        self.assertEqual(self.pick({"hook_event_name": "StopFailure"}), "sad")


class Settings(unittest.TestCase):
    def test_on_twice_and_off_leave_the_rest_alone(self):
        with tempfile.TemporaryDirectory() as t:
            f = Path(t) / "settings.json"
            mine = {"model": "x", "hooks": {"Stop": [{"hooks": [{"type": "command", "command": "mine"}]}]}}
            f.write_text(json.dumps(mine))
            with mock.patch.object(boink, "SETTINGS", f):
                boink.switch(True)
                boink.switch(True)
                data = json.loads(f.read_text())
                self.assertEqual([len(data["hooks"][e]) for e in boink.EVENTS], [1, 1, 1, 2, 1])
                boink.switch(False)
                self.assertEqual(json.loads(f.read_text()), mine)

    def test_switch_preserves_other_hooks_even_in_the_same_group(self):
        shared = {"type": "command", "command": "echo keep this"}
        mention = {"type": "command", "command": "python /external/boink.py lint"}
        exact_other_action = {"type": "command", "command": boink.command_line().replace(" hook", " demo")}
        other_type = {"type": "prompt", "prompt": "Review boink.py"}
        fake_python = {"type": "command", "command": boink.command_line().replace(f'"{sys.executable}"', "echo")}
        mine = {"type": "command", "command": boink.command_line()}
        legacy_python = {"type": "command", "command": boink.command_line().replace(f'"{sys.executable}"', '"/old/python3.9"')}
        kept = {"model": "synthetic", "hooks": {"Stop": [
            {"matcher": "custom", "hooks": [shared, other_type]},
            {"hooks": [mention, exact_other_action, fake_python]},
        ]}}
        initial = {"model": "synthetic", "hooks": {"Stop": [
            {"matcher": "custom", "hooks": [mine, shared, legacy_python, other_type]},
            {"hooks": [mention, exact_other_action, fake_python]},
        ]}}
        current = initial
        history = []

        def read():
            return json.dumps(current)

        def save(path, data):
            nonlocal current
            current = data
            history.append(data)

        with mock.patch.object(boink, "SETTINGS", Path("/synthetic/settings.json")), \
             mock.patch.object(Path, "exists", return_value=True), \
             mock.patch.object(Path, "read_text", side_effect=read), \
             mock.patch.object(boink, "save", side_effect=save), \
             mock.patch.object(boink.shutil, "copy"), mock.patch.object(boink, "load", return_value={}), \
             mock.patch.object(boink, "build"), mock.patch("builtins.print"):
            for action in ("on", "on", "off"):
                with mock.patch.object(sys, "argv", ["boink.py", action]):
                    boink.main()
        self.assertEqual(history[0], history[1], "install twice is idempotent")
        self.assertEqual(history[0]["hooks"]["Stop"][:2], kept["hooks"]["Stop"])
        self.assertEqual(current, kept)

    def test_hook_is_silent_on_junk_and_never_blocks(self):
        with tempfile.TemporaryDirectory() as t:
            for text in ("", "[]", "{", json.dumps(bash("PreToolUse", "ls"))):
                r = subprocess.run([sys.executable, boink.HERE / "boink.py", "hook"], input=text, text=True, capture_output=True, env={**os.environ, "BOINK_HOME": t})
                self.assertEqual((r.returncode, r.stdout, r.stderr), (0, "", ""), text)



class Characters(unittest.TestCase):
    def test_names_are_safe_folders(self):
        self.assertEqual(boink.called("../../Bánh Mì!"), "banh-mi")
        self.assertEqual(boink.called("đậu"), "dau")
        self.assertEqual(boink.called("party"), "my-party")
        self.assertEqual(boink.called("///"), "mine")

    def test_the_potato_and_the_cat_come_along(self):
        self.assertLessEqual({"khoai", "cat"}, set(boink.cast()))

    @unittest.skipUnless(sys.platform == "darwin" and boink.shutil.which("swiftc"), "macOS only")
    def test_a_picture_becomes_a_character(self):
        picture = Path(__file__).parent / "clips/khoai/party/003.webp"
        with tempfile.TemporaryDirectory() as home, mock.patch.object(boink, "HOME", Path(home)), mock.patch.object(boink, "play") as play:
            with mock.patch("builtins.print"):
                boink.make(str(picture), "--name", "Củ Khoai", "--eyes", "0.3,0.4,0.7,0.4")
            play.assert_called_once()
            self.assertEqual(boink.load(Path(home) / "config.json")["who"], "cu-khoai")
            for moment, count in (("party", 32), ("huh", 40), ("sad", 40), ("nope", 40)):
                self.assertEqual(len(list((Path(home) / "clips/cu-khoai" / moment).glob("*.png"))), count)


if __name__ == "__main__":
    unittest.main()
