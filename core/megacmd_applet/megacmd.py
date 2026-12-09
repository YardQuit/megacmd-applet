# megacmd.py: read the MEGAcmd account, sync, sync issue, backup and transfer state.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Collect MEGAcmd's state.

Runs the mega-* client commands, which talk to the running MEGAcmd engine,
and returns one dictionary:

    {"ok", "installed", "running", "loggedIn", "email", "usedBytes",
     "totalBytes", "usagePercent", "syncs": [...], "issues": [...],
     "backups": [...], "transfers": {...}, "transferList": [...], "unread": [...],
     "error"}

When the MEGAcmd engine (mega-cmd-server) is not running, "running" is false
and no mega-* command runs: each of them would start the engine again.

"ok" is false when it cannot be told whether anyone is logged in (MEGAcmd
busy or failing); "error" then says why. When logged in, "unread" names the
parts ("storage", "syncs", "sync issues", "backups", "transfers", "sync log")
whose command failed or timed out, and "error" carries a note about them;
those parts are left empty and must not be taken for "nothing there".

"issues" lists the sync issues (see parse_sync_issues); MEGAcmd is asked
for them only when a sync reports some. "transferList" lists the files
being transferred, waiting and lately transferred (see read_transfer_list);
MEGAcmd is asked for it only when collect() is told to.
"""

import json
import os
import pathlib
import re
import shutil
import signal
import subprocess
import time

from .model import issue_count, number

SYNC_COLUMNS = ["ID", "LOCALPATH", "REMOTEPATH", "RUN_STATE", "STATUS", "ERROR", "SIZE", "FILES", "DIRS"]
# Column separator for the sync table: the ASCII unit separator, which a
# folder name cannot contain, unlike "|".
SEPARATOR = "\x1f"
# A MEGAcmd sync ID; it never starts with "-", so it cannot pass for an option.
SYNC_ID = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_-]*")
WIDE_PATHS = "--path-display-size=4096"
ROW_SPLIT = re.compile(r"\s{2,}")
BACKUP_ROW = re.compile(r"(\d+)\s+(/.*\S)\s{2,}(/.*\S)\s{2,}(\S+)\s*")
HISTORY_ROW = re.compile(r"\s+(.*\S)\s{2,}(\w{3}, .*?\d{4} \d\d:\d\d:\d\d [+-]\d{4})\s+(\S+).*")
# The start of a MEGAcmd error message, e.g. "[API:err: 10:00:00]" or "[10:00:00 ERR".
MEGA_ERROR = re.compile(r"\[[^\]]*\bERR\b", re.IGNORECASE)
NOT_LOGGED_IN = re.compile(r"not logged in", re.IGNORECASE)
# The warning mega-sync adds to its output while syncs have issues.
ISSUES_WARNING = re.compile(r"\[[^\]]*\bERR\b\s+You have sync issues\b[^\]]*\]")
# The edges and lines of the boxed notices MEGAcmd prints now and then before a command's output.
BOX_EDGE = re.compile(r"\s*-{20,}\s*")
BOX_LINE = re.compile(r"\s*\|.*\|\s*")
# Most sync issues kept from one listing; a sync with thousands of them would make the state too big to poll.
ISSUE_LIMIT = 50
ISSUE_HEADER = re.compile(r"\[Details on issue (\S+)\]")
PARENT_SYNC = re.compile(r"Parent sync: (\S+) \(")
CLOUD_PREFIX = "<CLOUD>"
TRANSFER_COLUMNS = ["TYPE", "TAG", "STATE", "PROGRESS", "SOURCEPATH", "DESTINYPATH"]
TRANSFER_STATES = ("QUEUED", "ACTIVE", "PAUSED", "RETRYING", "COMPLETING", "COMPLETED", "CANCELLED", "FAILED")
TRANSFER_PROGRESS = re.compile(r"\s*([\d.]+)%\s+of\s+(.*\S)\s*")
# Most transfers in the queue read at once: enough to find the active ones
# at its head, few enough to poll while thousands of files wait.
QUEUE_LIMIT = 60
# Most finished transfers read at once, the newest first.
FINISHED_LIMIT = 10

# The MEGAcmd engine's process name, and where processes are listed.
ENGINE = "mega-cmd-server"
PROC = "/proc"
# The most seconds all commands of one collect() may take together.
STATUS_DEADLINE = 60

# Exit statuses run() reports for a command that timed out or could not start.
TIMED_OUT = 124
NOT_FOUND = 127


def run(args, timeout):
    """Run the command ARGS without a shell and return (exit status, output).

    The output is standard output followed by standard error, decoded as
    UTF-8 with undecodable bytes replaced. The command runs in a process
    group of its own; when it takes longer than TIMEOUT seconds the whole
    group is killed and the status is TIMED_OUT. A command that cannot be
    started gives NOT_FOUND.
    """
    try:
        process = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                   stderr=subprocess.PIPE, start_new_session=True)
    except OSError:
        return NOT_FOUND, ""
    try:
        out, err = process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        process.stdout.close()
        process.stderr.close()
        process.wait()
        return TIMED_OUT, ""
    return process.returncode, without_warnings((out + err).decode("utf-8", "replace"))


def without_warnings(output):
    """OUTPUT without MEGAcmd's warning about sync issues and without its boxed notices.

    mega-sync adds the warning to its output while syncs have issues, and
    any command may start with a boxed notice; neither is part of the
    command's answer.
    """
    lines = output.splitlines(keepends=True)
    kept = []
    index = 0
    while index < len(lines):
        line = lines[index].rstrip("\n")
        if ISSUES_WARNING.fullmatch(line.strip()):
            index += 1
            continue
        if BOX_EDGE.fullmatch(line):
            end = index + 1
            while end < len(lines) and BOX_LINE.fullmatch(lines[end].rstrip("\n")):
                end += 1
            if end > index + 1 and end < len(lines) and BOX_EDGE.fullmatch(lines[end].rstrip("\n")):
                index = end + 1
                continue
        kept.append(lines[index])
        index += 1
    return "".join(kept)


def error_text(output):
    """MEGAcmd's error message in OUTPUT, without its "[... ERR" prefix and brackets.

    Handles both "[API:10:00:00 ERR message]" and "[API:err: 10:00:00]
    message"; gives "MEGA command failed" when nothing is left.
    """
    text = output.strip()
    match = MEGA_ERROR.match(text)
    if match:
        inside, _, after = text[match.end():].partition("]")
        text = (after.strip() or inside).strip(" :")
    return text or "MEGA command failed"


def is_error(output):
    """True when OUTPUT starts with a MEGAcmd error message."""
    return bool(MEGA_ERROR.match(output.strip()))


def failed(code, output):
    """True when a listing command with exit status CODE and OUTPUT did not answer.

    That is when it timed out, could not start, or exited non-zero with a
    MEGAcmd error or nothing at all; a non-zero status with a plain message
    (such as "No backup configured.") still counts as an answer.
    """
    if code in (TIMED_OUT, NOT_FOUND):
        return True
    return code != 0 and (is_error(output) or not output.strip())


def engine_running(timeout=10):
    """True when this user's MEGAcmd engine is running; checked without starting it.

    Asks pgrep, or looks through /proc when pgrep is not installed.
    """
    code, _ = run(["pgrep", "-u", str(os.getuid()), "-x", ENGINE], timeout)
    if code == NOT_FOUND:
        return process_running(ENGINE)
    return code == 0


def process_running(name):
    """True when a process of this user whose command name is NAME is listed in PROC."""
    uid = os.getuid()
    try:
        entries = list(os.scandir(PROC))
    except OSError:
        return False
    for entry in entries:
        if not entry.name.isdigit():
            continue
        try:
            if entry.stat().st_uid == uid and pathlib.Path(entry.path, "comm").read_text().strip() == name:
                return True
        except OSError:
            continue
    return False


def parse_storage(text):
    """Return (used, total, percent) in bytes from `mega-df` output; zeroes without a storage line.

    The exact used byte count is taken when mega-df prints it whole, else it
    is worked out from the percentage.
    """
    match = re.search(r"USED STORAGE:\s*(\S+)\s+(\d+(?:\.\d+)?)%\s+of\s+(\d+)", text)
    if not match:
        return 0, 0, 0.0
    percent = number(match.group(2))
    total = int(match.group(3))
    used = int(match.group(1)) if match.group(1).isdigit() else int(total * percent / 100)
    return used, total, percent


def parse_syncs(text):
    """Return (syncs, unreadable) from `mega-sync` output separated by SEPARATOR.

    A line is a sync only when it has every column, a valid sync ID and an
    absolute local path; any other line except the header and blank lines is
    counted as unreadable. A folder name containing a line break therefore
    cannot pose as a sync of its own.
    """
    syncs = []
    unreadable = 0
    for line in text.splitlines():
        parts = [p.strip() for p in line.split(SEPARATOR)]
        if not line.strip() or parts[0] == "ID":
            continue
        if len(parts) != len(SYNC_COLUMNS) or not SYNC_ID.fullmatch(parts[0]) or not parts[1].startswith("/"):
            unreadable += 1
            continue
        row = dict(zip(SYNC_COLUMNS, parts, strict=True))
        syncs.append({
            "id": row["ID"],
            "local": row["LOCALPATH"],
            "remote": row["REMOTEPATH"],
            "runState": row["RUN_STATE"],
            "status": row["STATUS"],
            "error": "" if row["ERROR"] in ("", "NO") else row["ERROR"],
            "size": re.sub(r"\s+", " ", row["SIZE"]),
            "files": int(number(row["FILES"])),
            "dirs": int(number(row["DIRS"])),
        })
    return syncs, unreadable


def split_backup_row(line):
    """Split a backup table row (TAG LOCALPATH REMOTEPARENTPATH STATUS); None for other lines."""
    match = BACKUP_ROW.fullmatch(line)
    if not match:
        return None
    return {"tag": match.group(1), "local": match.group(2), "remote": match.group(3), "state": match.group(4)}


def parse_backups(text):
    """Return the backups in `mega-backup -l -h` output, each with its newest history entry.

    The output lists each backup as a table row followed by its details and
    its history of backups, oldest first.
    """
    backups = {}
    order = []
    current = None
    in_history = False
    for line in text.splitlines():
        row = split_backup_row(line)
        if row:
            current = backups.get(row["tag"])
            if current is None:
                row.update({"maxBackups": 0, "period": "", "next": "", "lastName": "", "lastDate": "",
                            "lastStatus": ""})
                current = backups[row["tag"]] = row
                order.append(row["tag"])
            in_history = False
            continue
        if current is None:
            continue
        stripped = line.strip()
        if "HISTORY OF BACKUPS" in line:
            in_history = True
        elif in_history:
            entry = HISTORY_ROW.fullmatch(line)
            if entry and not stripped.startswith("NAME"):
                current["lastName"], current["lastDate"], current["lastStatus"] = entry.groups()
        elif stripped.startswith("Max Backups:"):
            current["maxBackups"] = int(number(stripped.split(":", 1)[1]))
        elif stripped.startswith("Period:"):
            current["period"] = stripped.split(":", 1)[1].strip().strip('"')
        elif stripped.startswith("Next backup scheduled for:"):
            current["next"] = stripped.split(":", 1)[1].strip()

    return [backups[tag] for tag in order]


def parse_transfers(text):
    """Return download and upload counts and progress from `mega-transfers --summary`."""
    lines = [line for line in text.splitlines() if line.strip()]
    if len(lines) < 2 or "NUM DOWNLOADS" not in lines[0]:
        return {"downloads": 0, "uploads": 0, "downloaded": "", "downloadTotal": "", "uploaded": "", "uploadTotal": "",
                "downloadPercent": 0.0, "uploadPercent": 0.0}
    # NUM, DONE, TOTAL, % for downloads, then the same for uploads.
    values = [re.sub(r"\s+", " ", v) for v in ROW_SPLIT.split(lines[1].strip())]
    values += [""] * (8 - len(values))
    return {
        "downloads": int(number(values[0])), "downloaded": values[1], "downloadTotal": values[2],
        "downloadPercent": number(values[3].rstrip("%")),
        "uploads": int(number(values[4])), "uploaded": values[5], "uploadTotal": values[6],
        "uploadPercent": number(values[7].rstrip("%")),
    }


def parse_transfer_list(text):
    """Return the transfers in `mega-transfers` output with TRANSFER_COLUMNS separated by SEPARATOR.

    Each transfer is {"tag", "upload", "state", "percent", "size", "local",
    "cloud"}: "upload" is false for a download, "state" is one of
    TRANSFER_STATES, and "local" and "cloud" are the file's paths on this
    computer and in MEGA, kept exactly as given. Lines are split on "\n"
    only. Rows that do not have every column, a numeric tag, a known state
    and an absolute local path are left out, so a file name holding a
    separator or a line break drops its row. Such a name can pose as a
    transfer only by spelling out a whole row, with the separators, tag and
    state, in its own name.
    """
    transfers = []
    for line in text.split("\n"):
        parts = line.split(SEPARATOR)
        if len(parts) != len(TRANSFER_COLUMNS):
            continue
        kind, tag, state, progress = (part.strip() for part in parts[:4])
        source, target = parts[4], parts[5]
        upload = kind.startswith("\u21d1")
        if not (upload or kind.startswith("\u21d3")) or not tag.isdigit() or state not in TRANSFER_STATES:
            continue
        local, cloud = (source, target) if upload else (target, source)
        if not local.startswith("/"):
            continue
        match = TRANSFER_PROGRESS.fullmatch(progress)
        transfers.append({
            "tag": tag, "upload": upload, "state": state,
            "percent": number(match.group(1)) if match else 0.0,
            "size": re.sub(r"\s+", " ", match.group(2)) if match else "", "local": local, "cloud": cloud,
        })
    return transfers


def issue_field(value):
    """A cell of the sync issue table with its spaces evened out, and MEGAcmd's "-" for "nothing" given as ""."""
    value = re.sub(r"\s+", " ", value.strip())
    return "" if value == "-" else value


def parse_sync_issues(text):
    """Return the sync issues in `mega-sync-issues --detail --all` output separated by SEPARATOR.

    Each issue is {"id", "syncId", "reason", "paths"}, and each of its paths
    {"path", "cloud", "problem", "modified", "uploaded", "size"}: "cloud" is
    true for a path in MEGA (given without MEGAcmd's "<CLOUD>" prefix),
    "problem" says what is wrong with that path, if anything, and "size" is
    empty for a folder. Issues and syncs with IDs that could pass for an
    option, local paths that are not absolute and rows without every column
    are left out; at most ISSUE_LIMIT issues are kept.
    """
    issues = []
    current = None
    columns = None
    for line in text.splitlines():
        header = ISSUE_HEADER.fullmatch(line.strip())
        if header:
            if len(issues) == ISSUE_LIMIT:
                break
            current = {"id": header.group(1), "syncId": "", "reason": "", "paths": []}
            issues.append(current)
            columns = None
            continue
        if current is None or not line.strip():
            continue
        parts = line.split(SEPARATOR)
        if columns is None and len(parts) > 1 and parts[0].strip() == "PATH":
            columns = [part.strip() for part in parts]
        elif columns is not None:
            if len(parts) != len(columns):
                continue
            row = dict(zip(columns, parts, strict=True))
            path = row["PATH"].strip()
            cloud = path.startswith(CLOUD_PREFIX + "/")
            if not cloud and not path.startswith("/"):
                continue
            current["paths"].append({
                "path": path[len(CLOUD_PREFIX):] if cloud else path, "cloud": cloud,
                "problem": issue_field(row.get("PATH_ISSUE", "")),
                "modified": issue_field(row.get("LAST_MODIFIED", "")),
                "uploaded": issue_field(row.get("UPLOADED", "")), "size": issue_field(row.get("SIZE", "")),
            })
        elif parent := PARENT_SYNC.match(line):
            current["syncId"] = parent.group(1)
        elif not current["reason"]:
            current["reason"] = line.strip()
    return [issue for issue in issues if SYNC_ID.fullmatch(issue["id"]) and SYNC_ID.fullmatch(issue["syncId"])]


def load_fixture(path):
    """Return the saved state in PATH, after checking it is a JSON object."""
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
    if not isinstance(data, dict):
        raise ValueError(f"{path}: not a JSON object")
    return data


def blank_status():
    """A state with every field and nothing in it: installed, running, not logged in."""
    return {"ok": True, "installed": True, "running": True, "loggedIn": False, "email": "",
            "usedBytes": 0, "totalBytes": 0, "usagePercent": 0.0,
            "syncs": [], "issues": [], "backups": [], "transfers": parse_transfers(""), "transferList": [],
            "unread": [], "error": ""}


def unreadable_status(reason):
    """A state that could not be read, for REASON: "ok" false and "error" REASON."""
    return {**blank_status(), "ok": False, "error": reason}


def read_account(timeout):
    """Ask MEGAcmd who is logged in; return (logged in, e-mail, reason).

    "logged in" is True, False, or None when MEGAcmd's answer does not tell
    (busy, failing, or saying something unexpected); REASON then says why.
    """
    code, out = run(["mega-whoami"], timeout)
    match = re.search(r"Account e-mail:\s*(\S+)", out)
    if match:
        return True, match.group(1), ""
    if code == TIMED_OUT:
        return None, "", "MEGAcmd is busy"
    if NOT_LOGGED_IN.search(out):
        return False, "", ""
    if code == NOT_FOUND:
        return None, "", "MEGAcmd is not installed"
    detail = error_text(out) if out.strip() else ""
    return None, "", "Could not read the MEGA account" + (f": {detail}" if detail else "")


def read_syncs(timeout):
    """Return (syncs, unreadable lines) from mega-sync, or None when it did not answer (see failed)."""
    code, out = run(["mega-sync", "--col-separator=" + SEPARATOR, "--output-cols=" + ",".join(SYNC_COLUMNS)], timeout)
    if failed(code, out):
        return None
    return parse_syncs(out)


def read_sync_issues(timeout):
    """Return the sync issues (see parse_sync_issues), or None when MEGAcmd did not answer (see failed)."""
    code, out = run(["mega-sync-issues", "--detail", "--all", "--limit=0", "--disable-path-collapse",
                     "--col-separator=" + SEPARATOR], timeout)
    if failed(code, out):
        return None
    return parse_sync_issues(out)


def unread_note(parts):
    """A note saying which of PARTS could not be read, or "" for none."""
    if not parts:
        return ""
    names = list(parts)
    listed = names[0] if len(names) == 1 else ", ".join(names[:-1]) + " and " + names[-1]
    return f"Could not read the {listed} from MEGAcmd."


def read_storage(timeout):
    """Return (used bytes, total bytes, percent) from mega-df, or None when it did not answer or gave no total."""
    code, out = run(["mega-df"], timeout)
    used, total, percent = parse_storage(out)
    if failed(code, out) or total <= 0:
        return None
    return used, total, percent


def read_backups(timeout):
    """Return the backups (see parse_backups), or None when mega-backup did not answer (see failed)."""
    code, out = run(["mega-backup", "-l", "-h", WIDE_PATHS], timeout)
    return None if failed(code, out) else parse_backups(out)


def read_transfers(timeout):
    """Return the transfer summary (see parse_transfers), or None when mega-transfers did not answer."""
    code, out = run(["mega-transfers", "--summary"], timeout)
    return None if failed(code, out) else parse_transfers(out)


def read_transfer_list(timeout):
    """Return the transfers in the queue, in its order, then the newest finished ones (see parse_transfer_list).

    At most QUEUE_LIMIT queued and FINISHED_LIMIT finished transfers are
    read, sync and backup transfers among them; a finished one that is in
    the queue as well (it finished between the two runs) is listed once, in
    the queue. Returns None when mega-transfers did not answer (see
    failed). Runs mega-transfers twice, as MEGAcmd lists finished transfers
    before the queue and a limit would otherwise cut the queue off; both
    runs share the TIMEOUT seconds.
    """
    end = time.monotonic() + timeout
    common = ["mega-transfers", "--show-syncs", WIDE_PATHS, "--col-separator=" + SEPARATOR,
              "--output-cols=" + ",".join(TRANSFER_COLUMNS)]
    found = []
    for extra in ([f"--limit={QUEUE_LIMIT}"], ["--show-completed", "--only-completed", f"--limit={FINISHED_LIMIT}"]):
        code, out = run(common + extra, max(end - time.monotonic(), 0.1))
        if failed(code, out):
            return None
        queued = {transfer["tag"] for transfer in found}
        found += [transfer for transfer in parse_transfer_list(out) if transfer["tag"] not in queued]
    return found


def collect(timeout=20, deadline=STATUS_DEADLINE, transfer_list=False):
    """Return MEGAcmd's current state; each mega-* command gets TIMEOUT seconds, all of them DEADLINE.

    With TRANSFER_LIST, the files being transferred are listed too (see
    read_transfer_list). A part whose command would start after DEADLINE is
    not read (see "unread"); a stopped or busy engine gives its answer at
    once.
    """
    end = time.monotonic() + deadline

    def within(read):
        seconds = end - time.monotonic()
        return read(min(timeout, seconds)) if seconds > 0 else None

    status = blank_status()
    status["installed"] = shutil.which("mega-whoami") is not None
    if not status["installed"]:
        return status
    if not engine_running(min(10, deadline)):
        status["running"] = False
        return status

    logged_in, email, reason = read_account(min(timeout, end - time.monotonic()))
    if logged_in is None:
        return unreadable_status(reason)
    if not logged_in:
        return status
    status["loggedIn"] = True
    status["email"] = email
    unread = []
    notes = []

    storage = within(read_storage)
    if storage is None:
        unread.append("storage")
    else:
        status["usedBytes"], status["totalBytes"], status["usagePercent"] = storage

    found = within(read_syncs)
    if found is None:
        unread.append("syncs")
    else:
        status["syncs"], unreadable = found
        if unreadable:
            notes.append("Some syncs could not be read; list them with mega-sync in a terminal.")
        if any(issue_count(sync) for sync in status["syncs"]):
            issues = within(read_sync_issues)
            if issues is None:
                unread.append("sync issues")
            else:
                status["issues"] = issues

    parts = [("backups", "backups", read_backups), ("transfers", "transfers", read_transfers)]
    if transfer_list:
        parts.append(("sync log", "transferList", read_transfer_list))
    for name, field, read in parts:
        found = within(read)
        if found is None:
            unread.append(name)
        else:
            status[field] = found

    status["unread"] = unread
    status["error"] = " ".join(note for note in [unread_note(unread)] + notes if note)
    return status
