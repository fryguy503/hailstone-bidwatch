"""Offline tests. The clipboard, terminal credentials and Discord are all mocked."""
from contextlib import redirect_stderr, redirect_stdout
from importlib.util import module_from_spec, spec_from_file_location
import io
import json
import os
from pathlib import Path
import sys
import unittest
from unittest.mock import Mock, patch

sys.dont_write_bytecode = True
spec = spec_from_file_location("bidwatch_report", Path(__file__).parents[1] / "tools" / "report.py")
report = module_from_spec(spec)
spec.loader.exec_module(report)


def export(text):
    return b'return {\n    ["report"] = "' + text.encode("utf-8").hex().encode("ascii") + b'"\n}\n'


SAMPLE = "**Vex Thal**\n#6 Ashen Signet -> Thorne | 75 DKP\n★ Éloise"
DUMMY = "https://discord.com/api/webhooks/" + "1" * 18 + "/" + "x" * 64


class ReportTests(unittest.TestCase):
    def setUp(self):
        def use(target, name, **options):
            active = patch.object(target, name, **options)
            self.addCleanup(active.stop)
            return active.start()

        self.run_clip = use(report.subprocess, "run")
        self.getpass = use(report.getpass, "getpass", return_value=DUMMY)
        self.connect = use(report.http.client, "HTTPSConnection")
        self.connection = self.connect.return_value
        self.response = self.connection.getresponse.return_value
        self.response.status = 200
        self.response.read.return_value = b'{"id":"123"}'
        env = patch.dict(os.environ, {report.ENVIRONMENT: "", "SystemRoot": "C:/Windows"})
        env.start()
        self.addCleanup(env.stop)

    def invoke(self, *args, data=export(SAMPLE), confirmation="POST"):
        out, err = io.StringIO(), io.StringIO()
        with patch.object(Path, "open", return_value=io.BytesIO(data)), \
                patch("builtins.input", return_value=confirmation), \
                redirect_stdout(out), redirect_stderr(err):
            result = report.main(["example.lua", *args])
        for output in (out, err):
            self.assertNotIn("x" * 64, output.getvalue())
        return result, out.getvalue(), err.getvalue()

    def test_default_is_plain_preview(self):
        for raw in [export(SAMPLE), export(SAMPLE).replace(b"\n", b"\r\n")]:
            self.assertEqual(self.invoke(data=raw), (0, SAMPLE + "\n", ""))
        self.getpass.assert_not_called()
        self.connect.assert_not_called()
        self.run_clip.assert_not_called()

    def test_invalid_or_nonpublic_exports(self):
        raw = export("one")
        for bad in [b"", raw[:-2], raw.replace(b"report", b"ledger"),
                    raw + b"return 1", raw.replace(b"6f6e65", b"f"),
                    raw.replace(b"6f6e65", b"ff"), raw.replace(b"6f6e65", b"6F6E65"),
                    export(""), export("   "), export("\x1b[35m"),
                    export("hidden " + DUMMY), export(SAMPLE + "\0"),
                    raw.replace(b"\n}", b',\n    ["private"] = "12"\n}')]:
            with self.subTest(filename="example.lua", length=len(bad)):
                self.assertEqual(self.invoke("--post", data=bad)[0], 1)
        with patch.object(report, "MAX_BYTES", len(raw) - 1):
            self.assertEqual(self.invoke("--post", data=raw)[0], 1)
        self.connect.assert_not_called()
        self.getpass.assert_not_called()

    def test_copy_uses_stdin(self):
        with patch.object(sys, "platform", "win32"):
            self.assertEqual(self.invoke("--copy")[0], 0)
            self.run_clip.assert_called_once()
            args, kwargs = self.run_clip.call_args
            self.assertEqual(len(args[0]), 1)
            self.assertTrue(args[0][0].endswith("clip.exe"))
            self.assertEqual(kwargs["input"].decode("utf-16-le"), SAMPLE.replace("\n", "\r\n"))
            self.assertNotIn("shell", kwargs)
            self.run_clip.side_effect = OSError("Missing clipboard")
            self.assertEqual(self.invoke("--copy")[0], 1)
        with patch.object(sys, "platform", "darwin"):
            self.assertEqual(self.invoke("--copy")[0], 1)
        self.connect.assert_not_called()

    def test_parts_preserve_rows(self):
        text = "**Night**\n" + "\n".join(["#%d Éowyn ★ 🧙" % n for n in range(400)])
        chunks = report.discord_parts(text)
        self.assertGreater(len(chunks), 1)
        self.assertEqual("\n".join(chunks), text)
        self.assertTrue(all(len(c.encode("utf-16-le")) <= 4000 for c in chunks))
        self.assertEqual(len(report.discord_parts("🧙" * 1000)), 1)
        self.assertEqual(len(report.discord_parts("A" * 1998 + "\nB")), 1)
        self.assertEqual(len(report.discord_parts("A" * 1999 + "\nB")), 2)
        self.assertEqual(self.invoke("--post", data=export("🧙" * 1001))[0], 1)
        self.connect.assert_not_called()

    def test_post_requires_confirmation_even_with_env(self):
        os.environ[report.ENVIRONMENT] = DUMMY
        for answer in ["", "post", "yes", "POST "]:
            status, stdout, _ = self.invoke("--post", confirmation=answer)
            self.assertEqual(status, 0)
            self.assertIn(SAMPLE, stdout)
            self.assertIn("Cancelled", stdout)
        self.getpass.assert_not_called()
        self.connect.assert_not_called()

    def test_environment_and_multipart(self):
        os.environ[report.ENVIRONMENT] = DUMMY.replace("api/", "api/v10/")
        text = "@everyone <@123> " + ("a" * 1600) + "\n" + "b" * 1600
        status, stdout, _ = self.invoke("--post", data=export(text))
        self.assertEqual(status, 0)
        self.assertIn("2 message", stdout)
        self.assertEqual(self.connect.call_count, 2)
        self.connect.assert_called_with("discord.com", timeout=15)
        contents = []
        for args, kwargs in self.connection.request.call_args_list:
            self.assertEqual(args[0], "POST")
            self.assertTrue(args[1].startswith("/api/v10/webhooks/"))
            self.assertTrue(args[1].endswith("?wait=true"))
            payload = json.loads(kwargs["body"])
            self.assertEqual(payload["allowed_mentions"], {"parse": []})
            contents.append(payload["content"])
        self.assertEqual("\n".join(contents), text)
        self.getpass.assert_not_called()
        self.assertEqual(self.connection.close.call_count, 2)

    def test_rejects_unexpected_destinations(self):
        for url in [DUMMY.replace("https:", "http:"), DUMMY + "?wait=false", DUMMY + "#foo",
                    DUMMY.replace("discord.com", "discord.com.example.org"),
                    DUMMY.replace("discord.com", "discord.com@other.example.org"),
                    DUMMY.replace("/api/", "/api/../"), DUMMY + "\n", DUMMY + "/extra",
                    "https://discord.com/invite/", DUMMY.replace("/api/", "/notapi/")]:
            self.getpass.return_value = url
            self.assertEqual(self.invoke("--post")[0], 1)
        self.getpass.side_effect = report.getpass.GetPassWarning()
        self.assertEqual(self.invoke("--post")[0], 1)
        self.connect.assert_not_called()

    def test_no_redirects_no_retries_and_no_url_in_errors(self):
        for status in [301, 307, 401, 404, 429, 500]:
            self.response.status = status
            self.connection.request.reset_mock()
            result, _, err = self.invoke("--post")
            self.assertEqual(result, 1)
            self.assertIn(str(status), err)
            self.connection.request.assert_called_once()
        self.connection.request.side_effect = OSError(DUMMY)
        self.assertEqual(self.invoke("--post")[0], 1)
        self.connection.request.side_effect = None
        self.response.status = 200
        self.response.read.return_value = b"{}"
        self.assertEqual(self.invoke("--post")[0], 1)

    def test_partial_failure(self):
        self.connection.getresponse.side_effect = [self.response, Mock(status=429)]
        status, _, err = self.invoke("--post", data=export("A" * 1600 + "\n" + "y" * 1000))
        self.assertEqual(status, 1)
        self.assertIn("Confirmed 1 of 2", err)
        self.assertEqual(self.connection.close.call_count, 2)

    def test_no_command_line_url_or_conflicting_actions(self):
        for args in [("--post", DUMMY), ("--copy", "--post"), ("--po",)]:
            err = io.StringIO()
            with self.assertRaises(SystemExit), redirect_stderr(err):
                report.main(["example.lua", *args])
            self.assertNotIn(DUMMY, err.getvalue())
        self.connect.assert_not_called()
        self.run_clip.assert_not_called()


if __name__ == "__main__":
    unittest.main()
