"""Read one public Bidwatch report without loading or running any Lua."""
import argparse
import getpass
import http.client
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import warnings


MAX_BYTES = 8 << 20  # Hailstone's kMaxConfigFileBytes, including the table and hex.
MAX_UNITS = 2000
ENVIRONMENT = "BIDWATCH_DISCORD_WEBHOOK"
EXPORT = re.compile(rb'return \{\r?\n    \["report"\] = "([0-9a-f]+)"\r?\n\}\r?\n')
WEBHOOK = re.compile(
    r"https://discord\.com(?P<path>/api/(?:v10/)?webhooks/"
    r"(?P<id>[1-9][0-9]{15,19})/[A-Za-z0-9_-]{20,200})"
)
REDACT = re.compile(r"discord(?:app)?\.com/api/(?:v\d+/)?webhooks/", re.I)


class ReportError(Exception):
    """A diagnostic suitable for display, without request URLs or response bodies."""


def read_report(path):
    with path.open("rb") as source:
        raw = source.read(MAX_BYTES + 1)
    if len(raw) > MAX_BYTES:
        raise ReportError("This file exceeds the Hailstone config size limit.")
    match = EXPORT.fullmatch(raw)
    if not match:
        raise ReportError("Choose the saved Bidwatch report, separate from the character settings.")
    try:
        text = bytes.fromhex(match[1].decode("ascii")).decode("utf-8")
    except ValueError:
        raise ReportError("The report is incomplete or has invalid UTF-8.") from None
    if not text.strip() or re.search(r"[\x00-\x08\x0b-\x1f\x7f-\x9f]", text):
        raise ReportError("The report is empty or contains invalid control characters.")
    if REDACT.search(text):
        raise ReportError("Remove webhook links from the report before exporting.")
    return text


def discord_parts(text):
    # Each generated line is a complete Markdown heading, award or tally.
    # Respect row boundaries and count non-BMP characters conservatively.
    parts, lines, size = [], [], 0
    for line in text.split("\n"):
        units = len(line.encode("utf-16-le")) // 2
        if units > MAX_UNITS:
            raise ReportError("One report line exceeds Discord's limit. Shorten that row first.")
        if lines and size + 1 + units > MAX_UNITS:
            parts.append("\n".join(lines))
            lines, size = [], 0
        size += units + bool(lines)
        lines.append(line)
    parts.append("\n".join(lines))
    if any(not part.strip() for part in parts):
        raise ReportError("The report has an empty message. Remove blank lines before posting.")
    return parts


def copy_report(text):
    if sys.platform != "win32":
        raise ReportError("Automatic copy is Windows only. Run without --copy to print the report.")
    clip = Path(os.environ["SystemRoot"]) / "System32" / "clip.exe"
    data = text.replace("\n", "\r\n").encode("utf-16-le")
    try:
        subprocess.run([str(clip)], check=True, timeout=10, input=data,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (subprocess.SubprocessError, OSError):
        raise ReportError("Copy failed. Run without --copy to print the report.") from None


def destination():
    value = os.environ.get(ENVIRONMENT)
    if not value:
        # Refuse getpass's echoing fallback on consoles without hidden input.
        with warnings.catch_warnings():
            warnings.simplefilter("error", getpass.GetPassWarning)
            try:
                value = getpass.getpass("Discord webhook URL (hidden): ")
            except (getpass.GetPassWarning, OSError):
                raise ReportError("Hidden input unavailable. Use " + ENVIRONMENT + ".") from None
    match = WEBHOOK.fullmatch(value)
    if not match:
        raise ReportError("Use a Discord HTTPS webhook from discord.com without query parameters.")
    return match["path"], match["id"][-4:]


def deliver(path, part):
    payload = json.dumps({"content": part, "allowed_mentions": {"parse": []}}).encode("utf-8")
    # A direct HTTPS request keeps the host fixed and never follows redirects.
    conn = http.client.HTTPSConnection("discord.com", timeout=15)
    try:
        conn.request("POST", path + "?wait=true", body=payload, headers={
            "Content-Type": "application/json", "User-Agent": "Bidwatch-Report/1.0"
        })
        response = conn.getresponse()
        if response.status != 200:
            raise ReportError("Discord returned HTTP %d." % response.status)
        message = json.loads(response.read(128 * 1024))
        if not isinstance(message, dict) or not message.get("id"):
            raise ReportError("Discord did not confirm the message.")
    finally:
        conn.close()


def post_report(text):
    parts = discord_parts(text)
    path, suffix = destination()
    print(text)
    print("\nDestination webhook ID ends in %s. Messages to send: %d." % (suffix, len(parts)))
    if input("Type POST to send this report to Discord: ") != "POST":
        print("Cancelled. Nothing sent.")
        return
    for index, part in enumerate(parts):
        try:
            deliver(path, part)
        except (OSError, ValueError, http.client.HTTPException, ReportError) as exc:
            error = str(exc) if isinstance(exc, ReportError) else "Discord request failed."
            raise ReportError("%s Confirmed %d of %d. Check Discord before retrying."
                              % (error, index, len(parts))) from None
    print("Discord confirmed %d message(s)." % len(parts))


class Parser(argparse.ArgumentParser):
    def error(self, message):
        # argparse normally repeats an unrecognized argument, possibly a pasted URL.
        self.print_usage(sys.stderr)
        self.exit(2, "Pass one report path and at most one action. See --help.\n")


def main(argv=None):
    parser = Parser(description="Print a Bidwatch report from a local Hailstone export.",
                    allow_abbrev=False)
    parser.add_argument("report", type=Path, help="the Bidwatch report file saved from the ledger")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--copy", action="store_true", help="copy the report to the Windows clipboard")
    group.add_argument("--post", action="store_true",
                       help="preview and confirm a Discord post using %s or hidden input" % ENVIRONMENT)
    args = parser.parse_args(argv)
    try:
        text = read_report(args.report)
        if args.copy:
            copy_report(text)
            print("Copied the report.")
        elif args.post:
            post_report(text)
        else:
            print(text)
    except (EOFError, KeyboardInterrupt):
        print("Cancelled.", file=sys.stderr)
        return 1
    except ReportError as exc:
        print(str(exc), file=sys.stderr)
        return 1
    except (OSError, UnicodeError):
        print("Cannot read the report or write to the console.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main())
