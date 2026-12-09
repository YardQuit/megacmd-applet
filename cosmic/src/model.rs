// model.rs: the view the shared core prints, as Rust types.
// SPDX-License-Identifier: GPL-3.0-or-later

use serde::Deserialize;

/// Serde default for fields that are true unless the core says otherwise.
fn yes() -> bool {
    true
}

/// What the applet shows: MEGAcmd's state with its meaning and texts, as
/// `megacmd-applet status` prints it (see core/megacmd_applet/view.py).
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct View {
    /// False when the state could not be read; `kind_text` says why.
    #[serde(default = "yes")]
    pub ok: bool,
    /// Whether an account is logged in.
    pub logged_in: bool,
    /// The logged-in account's e-mail address.
    pub email: String,
    /// The overall state: "synced", "syncing", "paused", "warning", "error",
    /// "stopped", "off", "missing" or "unknown".
    pub kind: String,
    /// The overall state in words.
    pub kind_text: String,
    /// Whether the panel icon should ask for attention.
    pub attention: bool,
    /// While a saved state is shown, the note to show instead of running a
    /// button; empty when buttons run.
    pub actions_off: String,
    /// The buttons of the popup outside the rows.
    pub actions: PanelActions,
    /// The storage line, such as "860 GB of 2.00 TB (42%)".
    pub usage_text: String,
    /// The storage warning level: 0 when all is well, else 90 or 95.
    pub storage_level: u32,
    /// The transfer summary, one line a direction.
    pub transfers_text: String,
    /// The sync folders.
    pub syncs: Vec<SyncRow>,
    /// The backups.
    pub backups: Vec<BackupRow>,
    /// Files that are not syncing, at most five.
    pub issues: Vec<Issue>,
    /// A note on further files not syncing; empty when there are none.
    pub issues_more_text: String,
    /// The sync log: the files being transferred, when asked for.
    pub sync_log: SyncLog,
    /// The notifications to show now, in order.
    pub notices: Vec<Notice>,
    /// With `ok`, a note to show under the state; empty when all is well.
    pub error: String,
}

impl View {
    /// A view of a state that could not be read, saying so with TEXT: kind
    /// "unknown", nothing offered.
    pub fn unknown(text: impl Into<String>) -> Self {
        Self {
            ok: false,
            kind: "unknown".into(),
            kind_text: text.into(),
            ..Default::default()
        }
    }

    /// Whether the account, storage, syncs and backups can be shown.
    pub fn signed_in(&self) -> bool {
        self.ok && self.logged_in
    }

    /// The note to show under the state; empty when there is none.
    pub fn note(&self) -> &str {
        if self.ok { &self.error } else { "" }
    }
}

/// One sync folder with its state and texts.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct SyncRow {
    /// The row's title: the local folder and the folder in MEGA.
    pub title: String,
    /// A key that stays the same for this sync while the list changes.
    pub key: String,
    /// The sync's state, named as the overall one.
    pub kind: String,
    /// The second line: state, file count and size.
    pub meta: String,
    /// Whether the sync is paused.
    pub paused: bool,
    /// The row's buttons.
    pub actions: SyncActions,
}

/// One backup with its state and texts.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct BackupRow {
    /// The row's title: the local folder and the folder in MEGA.
    pub title: String,
    /// A key that stays the same for this backup while the list changes.
    pub key: String,
    /// "error" when the last backup failed, "synced" when one completed,
    /// "pending" before the first.
    pub kind: String,
    /// The second line: schedule, number kept and the last result.
    pub meta: String,
    /// The row's buttons.
    pub actions: BackupActions,
}

/// The buttons of a sync row.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(default)]
pub struct SyncActions {
    /// Pauses or resumes the sync.
    pub toggle: Option<Action>,
    /// Stops the sync, its files staying where they are.
    pub remove: Option<Action>,
    /// Opens the local folder.
    pub open: Option<Action>,
}

/// The buttons of a backup row.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(default)]
pub struct BackupActions {
    /// Opens the dialog that changes the schedule.
    pub edit: Option<Action>,
    /// Stops the backup, the copies made so far staying.
    pub remove: Option<Action>,
    /// Opens the local folder.
    pub open: Option<Action>,
}

/// The buttons of the popup that belong to no row; each is `None` when it
/// does not apply.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct PanelActions {
    /// What to do when nobody is logged in: log in or start MEGAcmd.
    pub offer: Option<Action>,
    /// Opens the dialog that adds a sync.
    pub add_sync: Option<Action>,
    /// Opens the dialog that adds a backup.
    pub add_backup: Option<Action>,
    /// Opens MEGA's web app.
    pub open_web: Option<Action>,
    /// Pauses or resumes every sync.
    pub toggle_all: Option<Action>,
}

/// The sync log: the toggle's texts and, while it is on, the transfers.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct SyncLog {
    /// Whether the log was asked for and `sections` are filled.
    pub shown: bool,
    /// The toggle's label while the log is off.
    pub show_label: String,
    /// The toggle's label while the log is on.
    pub hide_label: String,
    /// The toggle's tooltip: one sentence.
    pub hint: String,
    /// The groups of transfers: now, queued and finished.
    pub sections: Vec<LogSection>,
    /// The note to show when the log is on and empty; otherwise empty.
    pub empty_text: String,
}

/// One group of the sync log, such as the files in the queue.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct LogSection {
    /// "active", "queued" or "finished".
    pub key: String,
    /// The heading, with the count.
    pub title: String,
    /// The transfers shown.
    pub rows: Vec<LogRow>,
    /// A note on further transfers, such as "and 32 more"; empty if none.
    pub more_text: String,
}

/// One transfer of the sync log.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct LogRow {
    /// A key that stays the same for this transfer.
    pub key: String,
    /// The file's name.
    pub title: String,
    /// What is happening, without the folder.
    pub text: String,
    /// The local folder.
    pub folder: String,
    /// The second line: what is happening and the folder.
    pub meta: String,
    /// How much is done, 0 to 100.
    pub percent: f64,
}

/// A file that is not syncing, with the buttons that can settle it.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Issue {
    /// A key that stays the same for this file while the list changes.
    pub key: String,
    /// The file's name.
    pub title: String,
    /// The title of the sync the file belongs to.
    pub sync_title: String,
    /// One sentence saying what is wrong.
    pub text: String,
    /// One short line for each copy or path of the file.
    pub lines: Vec<String>,
    /// The buttons to show.
    pub actions: Vec<Action>,
}

/// A button the core offers: pressing it runs the core with `args`.
#[derive(Debug, Clone, PartialEq, Eq, Deserialize)]
#[serde(default)]
pub struct Action {
    /// The button's text.
    pub label: String,
    /// The button's tooltip: one sentence.
    pub hint: String,
    /// The core's command line, without the program name and options.
    pub args: Vec<String>,
    /// Whether the command opens a guided dialog in a terminal.
    pub dialog: bool,
    /// Empty, or the text shown after the first press of a button that asks
    /// twice.
    pub confirm: String,
    /// Whether MEGAcmd's state may change once the command ran, so a refresh
    /// follows it.
    pub refresh: bool,
}

impl Default for Action {
    /// A button with no text or command that refreshes the state after it.
    fn default() -> Self {
        Self {
            label: String::new(),
            hint: String::new(),
            args: Vec::new(),
            dialog: false,
            confirm: String::new(),
            refresh: true,
        }
    }
}

/// A notification the core decided is new.
#[derive(Debug, Clone, Default, Deserialize)]
#[serde(default)]
pub struct Notice {
    /// The notification's title, plain text.
    pub title: String,
    /// The notification's text, plain text.
    pub body: String,
    /// "normal" or "critical".
    pub urgency: String,
    /// "cloud" for storage use, "off" for being logged out or a stopped
    /// engine, "error" for a sync or backup problem.
    pub icon: String,
}

/// The symbolic icon of each state the core names, for the popup's rows and
/// header; states it does not know get the warning icon.
pub fn state_icon(kind: &str) -> &'static str {
    match kind {
        "synced" => "object-select-symbolic",
        "syncing" => "view-refresh-symbolic",
        "paused" => "media-playback-pause-symbolic",
        "pending" => "document-save-symbolic",
        "error" => "dialog-error-symbolic",
        "stopped" | "off" => "network-offline-symbolic",
        _ => "dialog-warning-symbolic",
    }
}

/// The applet's own panel icon for each state the core names, or the
/// attention icon when ATTENTION is set; states without an icon of their own
/// (such as "missing" and "unknown") get the neutral "off" icon unless the
/// core asks for attention.
pub fn panel_icon(kind: &str, attention: bool) -> &'static str {
    if attention {
        return "io.github.yardquit.MegaCmd-attention-symbolic";
    }
    match kind {
        "synced" => "io.github.yardquit.MegaCmd-synced-symbolic",
        "syncing" => "io.github.yardquit.MegaCmd-syncing-symbolic",
        "paused" => "io.github.yardquit.MegaCmd-paused-symbolic",
        _ => "io.github.yardquit.MegaCmd-off-symbolic",
    }
}

/// The symbolic icon of a notice's `icon` value.
pub fn notice_icon(icon: &str) -> &'static str {
    match icon {
        "cloud" => "folder-remote-symbolic",
        "off" => state_icon("off"),
        _ => state_icon("error"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Every kind the core can name for the overall state.
    const KINDS: [&str; 9] = [
        "synced", "syncing", "paused", "warning", "error", "stopped", "off", "missing", "unknown",
    ];

    #[test]
    fn a_view_reads_the_cores_field_names() {
        let view: View = serde_json::from_str(
            r#"{"ok": true, "loggedIn": true, "email": "user@example.com",
                "kind": "error", "kindText": "A sync needs attention",
                "attention": true, "actionsOff": "Preview: actions are off",
                "storageLevel": 90,
                "syncs": [{"id": "AbC1", "kind": "error", "paused": false,
                           "title": "~/Documents ↔ /Sync/Documents"}],
                "backups": [{"tag": "7", "kind": "pending",
                             "title": "~/Pictures → /Backups"}],
                "notices": [{"title": "MEGA sync stopped", "urgency": "critical", "icon": "error"}],
                "error": "Some syncs could not be read"}"#,
        )
        .unwrap();
        assert!(view.signed_in() && view.attention);
        assert_eq!(view.actions_off, "Preview: actions are off");
        assert_eq!(view.kind_text, "A sync needs attention");
        assert_eq!(view.storage_level, 90);
        assert_eq!(view.syncs[0].title, "~/Documents ↔ /Sync/Documents");
        assert_eq!(view.backups[0].kind, "pending");
        assert_eq!(view.notices[0].urgency, "critical");
        assert_eq!(view.note(), "Some syncs could not be read");
    }

    #[test]
    fn issues_are_read_with_their_buttons() {
        let view: View = serde_json::from_str(r#"{"issues": [{"key": "issue:a", "title": "Budget.ods",
            "syncTitle": "~/Documents", "text": "Two copies.", "lines": ["On MEGA: newer"],
            "actions": [{"label": "Keep both", "hint": "Keeps both.", "args": ["resolve", "i1", "both"]}]}],
            "issuesMoreText": "3 more"}"#)
        .unwrap();
        let issue = &view.issues[0];
        assert_eq!(issue.sync_title, "~/Documents");
        assert_eq!(issue.lines, ["On MEGA: newer"]);
        assert_eq!(issue.actions[0].args, ["resolve", "i1", "both"]);
        assert!(!issue.actions[0].dialog && issue.actions[0].confirm.is_empty());
        assert_eq!(view.issues_more_text, "3 more");
    }

    #[test]
    fn the_sync_log_is_read_with_its_sections() {
        let view: View = serde_json::from_str(
            r#"{"syncLog": {"shown": true, "showLabel": "Show sync log",
                "hideLabel": "Hide sync log", "hint": "Lists files.",
                "sections": [{"key": "queued", "title": "In queue (35)",
                  "rows": [{"key": "transfer:1", "title": "notes.md",
                            "text": "Waiting", "folder": "~/Work",
                            "meta": "Waiting \u00b7 ~/Work", "percent": 62.5}],
                  "moreText": "and 32 more"}],
                "emptyText": ""}}"#,
        )
        .unwrap();
        let log = &view.sync_log;
        assert!(log.shown && log.empty_text.is_empty());
        assert_eq!(log.hide_label, "Hide sync log");
        assert_eq!(log.hint, "Lists files.");
        let section = &log.sections[0];
        assert_eq!(section.title, "In queue (35)");
        assert_eq!(section.more_text, "and 32 more");
        let row = &section.rows[0];
        assert_eq!(
            (row.title.as_str(), row.folder.as_str()),
            ("notes.md", "~/Work")
        );
        assert_eq!(row.meta, "Waiting \u{b7} ~/Work");
        assert_eq!(row.percent, 62.5);
    }

    #[test]
    fn a_view_without_the_log_has_it_hidden_and_empty() {
        let view: View = serde_json::from_str(r#"{"kind": "synced"}"#).unwrap();
        assert!(!view.sync_log.shown && view.sync_log.sections.is_empty());
        let view: View = serde_json::from_str(
            r#"{"syncLog": {"shown": true, "emptyText": "Nothing is being synced."}}"#,
        )
        .unwrap();
        assert_eq!(view.sync_log.empty_text, "Nothing is being synced.");
    }

    #[test]
    fn a_button_refreshes_unless_the_core_says_it_does_not() {
        let view: View = serde_json::from_str(
            r#"{"syncs": [{"actions": {
                  "toggle": {"args": ["pause", "s1"]},
                  "open": {"args": ["open-folder", "/x"], "refresh": false}}}]}"#,
        )
        .unwrap();
        let sync = &view.syncs[0].actions;
        assert!(sync.toggle.as_ref().unwrap().refresh);
        assert!(!sync.open.as_ref().unwrap().refresh);
    }

    #[test]
    fn row_and_panel_buttons_are_read() {
        let view: View = serde_json::from_str(
            r#"{"syncs": [{"actions": {
                  "toggle": {"label": "Pause", "args": ["pause", "s1"]},
                  "remove": {"label": "Remove", "args": ["remove-sync", "s1"],
                             "confirm": "Press again"}}}],
                "backups": [{"actions": {"edit": {"label": "Change", "dialog": true,
                             "args": ["guided", "mega-edit-backup", "--", "7"]}}}],
                "actions": {"offer": {"label": "Log in to MEGA", "dialog": true,
                                      "args": ["guided", "mega-account-login"]},
                            "toggleAll": null}}"#,
        )
        .unwrap();
        let sync = &view.syncs[0].actions;
        assert_eq!(sync.toggle.as_ref().unwrap().args, ["pause", "s1"]);
        assert_eq!(sync.remove.as_ref().unwrap().confirm, "Press again");
        assert!(sync.open.is_none());
        assert!(view.backups[0].actions.edit.as_ref().unwrap().dialog);
        assert_eq!(view.actions.offer.as_ref().unwrap().label, "Log in to MEGA");
        assert!(view.actions.toggle_all.is_none() && view.actions.open_web.is_none());
    }

    #[test]
    fn an_unreadable_state_shows_no_rows_and_no_note() {
        let view: View = serde_json::from_str(
            r#"{"ok": false, "loggedIn": false, "kind": "unknown",
                "kindText": "MEGAcmd is busy", "error": "MEGAcmd is busy"}"#,
        )
        .unwrap();
        assert!(!view.signed_in());
        assert_eq!(view.note(), "");
    }

    #[test]
    fn the_start_view_is_unknown_with_nothing_offered() {
        let view = View::unknown("");
        assert_eq!(view.kind, "unknown");
        assert!(view.actions.offer.is_none() && !view.signed_in());
        assert_eq!(panel_icon(&view.kind, false), panel_icon("off", false));
    }

    #[test]
    fn missing_fields_leave_the_view_readable() {
        let view: View = serde_json::from_str(r#"{"kind": "off"}"#).unwrap();
        assert!(view.ok && !view.logged_in);
        assert!(view.syncs.is_empty());
    }

    #[test]
    fn every_state_has_its_own_panel_icon() {
        let kinds = ["synced", "syncing", "paused", "stopped"];
        let icons: std::collections::HashSet<_> =
            kinds.iter().map(|kind| panel_icon(kind, false)).collect();
        assert_eq!(icons.len(), kinds.len());
        assert_eq!(panel_icon("off", false), panel_icon("stopped", false));
    }

    #[test]
    fn attention_overrides_the_states_icon() {
        for kind in ["missing", "error", "warning", "synced"] {
            assert_eq!(
                panel_icon(kind, true),
                "io.github.yardquit.MegaCmd-attention-symbolic",
                "{kind}"
            );
        }
        assert_ne!(panel_icon("error", false), panel_icon("error", true));
    }

    #[test]
    fn missing_and_unknown_never_look_synced() {
        for kind in ["missing", "unknown", "something-new"] {
            assert_eq!(panel_icon(kind, false), panel_icon("off", false), "{kind}");
            assert_ne!(
                panel_icon(kind, false),
                panel_icon("synced", false),
                "{kind}"
            );
            assert_eq!(state_icon(kind), state_icon("warning"), "{kind}");
        }
    }

    #[test]
    fn each_backup_kind_has_its_own_row_icon() {
        let icons: std::collections::HashSet<_> = ["error", "synced", "pending"]
            .iter()
            .map(|kind| state_icon(kind))
            .collect();
        assert_eq!(icons.len(), 3);
    }

    #[test]
    fn each_notice_icon_has_its_own_symbol() {
        let icons: std::collections::HashSet<_> = ["error", "off", "cloud"]
            .iter()
            .map(|icon| notice_icon(icon))
            .collect();
        assert_eq!(icons.len(), 3);
    }

    #[test]
    fn every_panel_icon_ships_with_the_applet() {
        let icons = concat!(env!("CARGO_MANIFEST_DIR"), "/data/icons");
        for kind in KINDS {
            let file = format!("{icons}/{}.svg", panel_icon(kind, false));
            assert!(std::path::Path::new(&file).is_file(), "{file} is missing");
        }
    }
}
