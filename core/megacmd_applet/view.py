# view.py: everything an applet shows for one MEGAcmd state.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build the view an applet draws: MEGAcmd's state with its meaning and texts.

build_view() fills in every field of the collected state (see megacmd.py)
and adds:

    "kind", "kindText", "badgeColour"   overall state (see model.KINDS)
    "offer", "offerText", "offerHint"   what to offer when not logged in:
                                        "start", "login" or "" (nothing)
    "attention"                         whether the state asks for attention
    "anyRunning"                        whether "pause all" applies
    "usageText", "storageLevel"         storage line and warning level
    "transfersText"                     transfer summary, one line a direction
    "syncs"[i]: "key", "title", "kind", "badgeColour", "meta", "paused",
                "localDisplay", "actions": {"toggle", "remove", "open"}
    "issues"[i]: "key", "title", "text", "lines", "syncTitle", "actions"
                                        the first sync issues: the file's
                                        name, what is wrong, one line per
                                        copy or path, the sync's title, and
                                        a list of buttons (see below)
    "issuesMoreText"                    how many more files are not syncing,
                                        or ""
    "backups"[i]: "key", "title", "kind", "badgeColour", "failed", "meta",
                  "localDisplay", "actions": {"edit", "remove", "open"}
    "actions": {"offer", "addSync",     the panel's buttons; "offer" is null
                "addBackup", "openWeb", when there is nothing to offer and
                "toggleAll"}            "toggleAll" when there are no syncs
    "syncLog": {"shown", "showLabel",   the sync log: whether it was read
                "hideLabel", "hint",    (status --sync-log), the toggle's
                "sections",             labels and hint, its groups of files
                "emptyText"}            (see model.transfer_list_sections)
                                        and, when shown with none, the note
                                        to show instead
    "actionsOff"                        "" or, while a saved state is
                                        previewed, the note to show instead
                                        of running any action
    "notices"                           notifications to show (see notices.py)

Each button is {"label", "hint", "args", "dialog", "confirm", "refresh"}:
its text, a sentence saying what it does, the core command line to run when
it is pressed, whether that opens a guided dialog in a terminal (applets
then refresh for a while, as the dialog changes MEGAcmd's state), for a
button that asks twice, the text to show after the first press ("" for the
others), and whether applets refresh after running it (false for the
commands that leave MEGAcmd's state alone).

When "ok" is false the state could not be read: "kind" is "unknown",
"kindText" and "error" say why, "loggedIn" is false and "offer" is "".
Otherwise "error" is a note to show under the state, or "".

Applets show these fields as they are, so every desktop says the same.
"""

from . import megacmd, model

# The settings build_view() uses when it is given none.
DEFAULT_SETTINGS = {"terminal": "", "syncFolder": "/", "backupFolder": "/Backups", "preview": False,
                    "syncLog": False}

# The core commands that leave MEGAcmd's state as it was, so no refresh follows them.
QUIET_COMMANDS = ("open-folder", "open-web")

# Most sync issues the view shows; the rest are counted in "issuesMoreText".
ISSUES_SHOWN = 5


def build_view(status, home="", notices=None, settings=None):
    """Return STATUS with its meaning, texts and buttons; HOME shortens local paths to "~".

    SETTINGS holds the applet's settings the buttons depend on: "terminal"
    (the command guided dialogs open in, "" to let the core find one),
    "syncFolder" and "backupFolder" (MEGA folders the dialogs suggest),
    "preview" (true while a saved state is shown) and "syncLog" (true when
    the sync log is shown).
    """
    settings = {**DEFAULT_SETTINGS, **(settings or {})}
    view = {**megacmd.blank_status(), **status}
    kind = model.overall_kind(view)
    if not view["ok"]:
        view["loggedIn"] = False
        view["error"] = view["error"] or model.OVERALL_TEXT["unknown"]
    view["kind"] = kind
    view["kindText"] = view["error"] if not view["ok"] else model.overall_text(view, kind)
    view["badgeColour"] = model.BADGE_COLOUR[kind]
    view["offer"] = model.offer(view)
    view["offerText"] = model.OFFER_TEXT.get(view["offer"], "")
    view["offerHint"] = model.OFFER_HINT.get(view["offer"], "")
    view["attention"] = kind in model.ATTENTION_KINDS
    view["anyRunning"] = model.any_running(view["syncs"])
    view["usageText"] = model.usage_text(view)
    view["storageLevel"] = model.storage_level(model.storage_percent(view))
    view["transfersText"] = model.transfers_text(view["transfers"])
    issues = view["issues"] or []
    view["issues"] = [issue_row(issue, view["syncs"], home) for issue in issues[:ISSUES_SHOWN]]
    view["issuesMoreText"] = issues_more_text(view["syncs"], len(issues), len(view["issues"]))
    view["syncs"] = [sync_row(sync, home) for sync in view["syncs"] or []]
    view["backups"] = [backup_row(backup, home, settings["terminal"]) for backup in view["backups"] or []]
    view["actions"] = panel_actions(view, settings)
    view["syncLog"] = sync_log(view, home, settings["syncLog"])
    view["actionsOff"] = model.ACTIONS_OFF_TEXT if settings["preview"] else ""
    view["notices"] = list(notices or [])
    return view


def sync_log(view, home, shown):
    """The sync log of VIEW, with its groups of files when SHOWN (see build_view)."""
    sections = model.transfer_list_sections(view["transferList"], view["transfers"], home) if shown else []
    text = model.TRANSFER_LIST_TEXT
    unread = "sync log" in (view.get("unread") or [])
    return {"shown": shown, "showLabel": text["show"], "hideLabel": text["hide"], "hint": text["hint"],
            "sections": sections, "emptyText": text["empty"] if shown and not sections and not unread else ""}


def button(name, args, dialog=False, label=None, hint=None):
    """The button NAME of model.ACTION_TEXT (with LABEL or HINT instead of its own) that runs the core command ARGS.

    "refresh" tells whether MEGAcmd's state may change once the command ran;
    it does not for the commands in QUIET_COMMANDS.
    """
    text, own_hint, confirm = model.ACTION_TEXT.get(name, ("", "", ""))
    args = [str(arg) for arg in args]
    return {"label": label or text, "hint": hint or own_hint, "args": args, "dialog": dialog, "confirm": confirm,
            "refresh": args[0] not in QUIET_COMMANDS}


def guided_args(name, terminal, *args):
    """The core command line that opens the guided dialog NAME with ARGS in TERMINAL ("" for any)."""
    return ["guided"] + ([f"--terminal={terminal}"] if terminal else []) + [name, "--", *args]


def panel_actions(view, settings):
    """The panel's buttons for VIEW: the offer, adding a sync or backup, MEGA's web app, pausing all."""
    terminal = settings["terminal"]
    offer = None
    if view["offer"]:
        offer = button("", guided_args("mega-account-login", terminal), dialog=True, label=view["offerText"],
                       hint=view["offerHint"])
    toggle = None
    if view["syncs"]:
        toggle = button("pause-all" if view["anyRunning"] else "resume-all", ["toggle-all"])
    return {"offer": offer,
            "addSync": button("add-sync", guided_args("mega-add-sync", terminal, settings["syncFolder"]), dialog=True),
            "addBackup": button("add-backup", guided_args("mega-add-backup", terminal, settings["backupFolder"]),
                                dialog=True),
            "openWeb": button("open-web", ["open-web"]),
            "toggleAll": toggle}


def sync_row(sync, home):
    """SYNC with its key, title, state, badge colour, second line, shortened local path and buttons."""
    kind = model.sync_kind(sync)
    paused = model.sync_paused(sync)
    sync_id = str(sync.get("id") or "")
    actions = {"toggle": button("resume" if paused else "pause", ["resume" if paused else "pause", sync_id]),
               "remove": button("remove-sync", ["remove-sync", sync_id]),
               "open": button("open-folder", ["open-folder", sync.get("local") or ""])}
    return {**sync, "key": model.item_key("sync", sync), "title": model.sync_title(sync, home), "kind": kind,
            "badgeColour": model.BADGE_COLOUR[kind], "meta": model.sync_meta(sync), "paused": paused,
            "localDisplay": model.home_path(sync.get("local"), home), "actions": actions}


def backup_row(backup, home, terminal=""):
    """BACKUP with its key, title, state, badge colour, whether it failed, second line, local path and buttons.

    Its edit button opens mega-edit-backup in TERMINAL ("" for any).
    """
    kind = model.backup_kind(backup)
    tag = str(backup.get("tag") or "")
    edit = guided_args("mega-edit-backup", terminal, tag, backup.get("period") or "", backup.get("maxBackups") or "")
    actions = {"edit": button("edit-backup", edit, dialog=True),
               "remove": button("remove-backup", ["remove-backup", tag]),
               "open": button("open-folder", ["open-folder", backup.get("local") or ""])}
    return {**backup, "key": model.item_key("backup", backup), "title": model.backup_title(backup, home),
            "kind": kind, "badgeColour": model.BACKUP_COLOUR[kind], "failed": model.backup_failed(backup),
            "meta": model.backup_meta(backup), "localDisplay": model.home_path(backup.get("local"), home),
            "actions": actions}


def issue_row(issue, syncs, home):
    """ISSUE with its key, title, text, lines, its sync's title and the buttons that settle it.

    A conflict between two copies gets one button for each of model.CHOICES,
    which runs `resolve ID CHOICE VERSION`; any other issue gets one that
    opens its folder.
    """
    sync = next((sync for sync in syncs or [] if sync.get("id") == issue.get("syncId")), None)
    if model.issue_conflict(issue):
        version = model.issue_version(issue)
        actions = [button("", ["resolve", issue.get("id"), choice, version], label=label, hint=hint)
                   for choice, label, hint in model.CHOICES]
    else:
        folder = model.issue_folder(issue, sync)
        actions = [button("open-folder", ["open-folder", folder])] if folder else []
    return {**issue, "key": model.issue_key(issue), "title": model.issue_name(issue) or "Unnamed item",
            "text": model.issue_text(issue), "lines": model.issue_lines(issue, home),
            "syncTitle": model.sync_title(sync, home) if sync else "", "actions": actions}


def issues_more_text(syncs, listed, shown):
    """How many more files are not syncing than the SHOWN of the LISTED issues, or "" for none."""
    total = max(sum(model.issue_count(sync) for sync in syncs or []), listed)
    if total <= shown:
        return ""
    return model.plural(total - shown, "more file") + " not syncing; list them with mega-sync-issues in a terminal."
