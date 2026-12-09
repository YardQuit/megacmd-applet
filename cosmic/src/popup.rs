// popup.rs: the MEGA applet's popup.
// SPDX-License-Identifier: GPL-3.0-or-later

use cosmic::applet::{menu_button, padded_control};
use cosmic::iced::widget::text::Wrapping;
use cosmic::iced::widget::{column, row};
use cosmic::iced::{Alignment, Color, Length, Limits};
use cosmic::widget::{button, divider, icon, scrollable, text, tooltip};
use cosmic::{Application, Element};

use crate::app::{Applet, Message};
use crate::model::{Action, Issue, LogRow, state_icon};

/// The popup's width, room for a folder pair on one line.
pub const WIDTH: f32 = 440.0;

/// The popup: the overall state, the account's storage and transfers, the
/// files that are not syncing, the sync folders and backups with their
/// buttons, and the core's buttons to pause or resume all syncing, add more
/// and open MEGA. When nobody is logged in it shows the state and the core's
/// offer (to log in or start MEGAcmd).
pub fn view(app: &Applet) -> Element<'_, Message> {
    let view = &app.view;
    let actions = &view.actions;
    let mut content = column![padded_control(
        row![
            icon::from_name(state_icon(&view.kind)).size(24),
            column![
                text::heading("MEGA"),
                text::caption(view.kind_text.as_str()).wrapping(Wrapping::WordOrGlyph),
            ]
            .width(Length::Fill),
        ]
        .spacing(8)
        .align_y(Alignment::Center)
    )]
    .padding([8, 0]);

    if view.signed_in() {
        content = content.push(account(app));
        content = content.push(sync_log(app));
        content = content.push(panel_button(actions.toggle_all.as_ref()));
        content = content.push(separator());
        if !view.issues.is_empty() {
            content = content.push(heading("Not syncing"));
            for issue in &view.issues {
                content = content.push(issue_block(issue));
            }
            if !view.issues_more_text.is_empty() {
                content = content.push(padded_control(
                    text::caption(view.issues_more_text.as_str()).wrapping(Wrapping::WordOrGlyph),
                ));
            }
            content = content.push(separator());
        }
        content = content.push(heading("Sync folders"));
        for sync in &view.syncs {
            let toggle_icon = if sync.paused {
                "media-playback-start-symbolic"
            } else {
                "media-playback-pause-symbolic"
            };
            content = content.push(item_row(
                app,
                Item {
                    key: &sync.key,
                    icon_name: state_icon(&sync.kind),
                    title: &sync.title,
                    meta: &sync.meta,
                    main: sync
                        .actions
                        .toggle
                        .as_ref()
                        .map(|action| (toggle_icon, action)),
                    open: sync.actions.open.as_ref(),
                    remove: sync.actions.remove.as_ref(),
                },
            ));
        }
        content = content.push(panel_button(actions.add_sync.as_ref()));
        content = content.push(separator());
        content = content.push(heading("Backups"));
        for backup in &view.backups {
            content = content.push(item_row(
                app,
                Item {
                    key: &backup.key,
                    icon_name: state_icon(&backup.kind),
                    title: &backup.title,
                    meta: &backup.meta,
                    main: backup
                        .actions
                        .edit
                        .as_ref()
                        .map(|action| ("emblem-system-symbolic", action)),
                    open: backup.actions.open.as_ref(),
                    remove: backup.actions.remove.as_ref(),
                },
            ));
        }
        content = content.push(panel_button(actions.add_backup.as_ref()));
        content = content.push(separator());
        content = content.push(panel_button(actions.open_web.as_ref()));
    } else {
        content = content.push(panel_button(actions.offer.as_ref()));
    }

    for note in [app.action_status.as_str(), view.note()] {
        if !note.is_empty() {
            content = content.push(padded_control(
                text::caption(note).wrapping(Wrapping::WordOrGlyph),
            ));
        }
    }

    app.core()
        .applet
        .popup_container(scrollable(content).height(Length::Shrink))
        .limits(Limits::NONE.width(WIDTH).min_height(1.0).max_height(1000.0))
        .into()
}

/// The account's address, storage line (highlighted when storage runs
/// short) and transfers.
fn account(app: &Applet) -> Element<'_, Message> {
    let view = &app.view;
    let mut lines =
        column![text::body(view.email.as_str()).wrapping(Wrapping::WordOrGlyph)].spacing(2);
    if !view.usage_text.is_empty() {
        let mut stored = text::body(format!("Stored: {}", view.usage_text));
        if view.storage_level > 0 {
            stored = stored.class(warning_text());
        }
        lines = lines.push(stored);
    }
    if !view.transfers_text.is_empty() {
        lines = lines.push(text::caption(view.transfers_text.as_str()));
    }
    padded_control(lines).into()
}

/// The sync log's toggle and, while the log is on, its sections: each a
/// heading, the transfers and a dimmed note on further ones. The labels and
/// notes come from the core.
fn sync_log(app: &Applet) -> Element<'_, Message> {
    let log = &app.view.sync_log;
    let label = if app.sync_log {
        &log.hide_label
    } else {
        &log.show_label
    };
    let mut lines = column![tooltip(
        menu_button(text::body(label.as_str())).on_press(Message::ToggleSyncLog),
        text::caption(log.hint.as_str()),
        tooltip::Position::Bottom,
    )];
    if app.sync_log && log.shown {
        for section in &log.sections {
            lines = lines.push(heading(&section.title));
            for row in &section.rows {
                lines = lines.push(log_row(row));
            }
            if !section.more_text.is_empty() {
                lines = lines.push(dimmed(&section.more_text));
            }
        }
        if !log.empty_text.is_empty() {
            lines = lines.push(dimmed(&log.empty_text));
        }
    }
    lines.into()
}

/// A dimmed, wrapping note.
fn dimmed(note: &str) -> Element<'_, Message> {
    padded_control(text::caption(note).wrapping(Wrapping::WordOrGlyph)).into()
}

/// One transfer of the sync log: the file's name and under it what happens,
/// both cut short with an ellipsis so they never widen the popup.
fn log_row(row: &LogRow) -> Element<'_, Message> {
    padded_control(
        column![
            text::body(row.title.as_str())
                .wrapping(Wrapping::None)
                .width(Length::Fill),
            text::caption(row.meta.as_str())
                .wrapping(Wrapping::None)
                .width(Length::Fill),
        ]
        .width(Length::Fill),
    )
    .into()
}

/// The text style of a warning, in the theme's colour for negative states.
fn warning_text() -> cosmic::theme::Text {
    let colour = cosmic::theme::active().cosmic().destructive_text_color();
    cosmic::theme::Text::Color(Color::from(colour))
}

/// A section heading reading LABEL.
fn heading(label: &str) -> Element<'_, Message> {
    padded_control(text::heading(label)).into()
}

/// One file that is not syncing: its name, sync, what is wrong and a line
/// for each copy, then the core's buttons for it. Pressing a button runs the
/// core with that button's arguments. Texts and buttons wrap.
fn issue_block(issue: &Issue) -> Element<'_, Message> {
    let mut lines = column![
        text::body(issue.title.as_str()).wrapping(Wrapping::WordOrGlyph),
        text::caption(issue.sync_title.as_str()).wrapping(Wrapping::WordOrGlyph),
        text::caption(issue.text.as_str()).wrapping(Wrapping::WordOrGlyph),
    ]
    .spacing(2);
    for line in &issue.lines {
        lines = lines.push(text::caption(line.as_str()).wrapping(Wrapping::WordOrGlyph));
    }
    let buttons = issue
        .actions
        .iter()
        .fold(row![].spacing(8), |buttons, action| {
            buttons.push(tooltip(
                button::standard(action.label.as_str()).on_press(Message::Act(action.clone())),
                text::caption(action.hint.as_str()),
                tooltip::Position::Bottom,
            ))
        });
    padded_control(lines.push(buttons.wrap()).spacing(4)).into()
}

/// A horizontal line between sections.
fn separator<'a>() -> Element<'a, Message> {
    padded_control(divider::horizontal::default())
        .padding([4, 12])
        .into()
}

/// A full-width menu button for the core's button ACTION with its hint as
/// tooltip; nothing when the core offers none.
fn panel_button(action: Option<&Action>) -> Element<'_, Message> {
    let Some(action) = action else {
        return column![].into();
    };
    tooltip(
        menu_button(text::body(action.label.as_str())).on_press(Message::Act(action.clone())),
        text::caption(action.hint.as_str()),
        tooltip::Position::Bottom,
    )
    .into()
}

/// What a row of the sync or backup list shows and does; a button the core
/// does not offer is left out.
struct Item<'a> {
    /// The key that stays the same for this sync or backup.
    key: &'a str,
    /// The state icon.
    icon_name: &'static str,
    /// The first line: the folder pair.
    title: &'a str,
    /// The second line.
    meta: &'a str,
    /// The main button with its icon.
    main: Option<(&'static str, &'a Action)>,
    /// The button that opens the local folder.
    open: Option<&'a Action>,
    /// The button that removes the sync or backup.
    remove: Option<&'a Action>,
}

/// One sync folder or backup: its status icon, title and second line, and
/// buttons for its main action, opening its folder and removing it. Removing
/// asks twice when the core's button says so: the first press arms the
/// button for a few seconds and shows the core's confirm text in place of
/// the second line. The texts
/// wrap, also inside long names, so they never push the buttons aside.
fn item_row<'a>(app: &'a Applet, item: Item<'a>) -> Element<'a, Message> {
    let mut buttons = row![].spacing(8).align_y(Alignment::Center);
    let mut meta = item.meta;
    if let Some((name, action)) = item.main {
        buttons = buttons.push(icon_button(name, action.hint.as_str(), action));
    }
    if let Some(action) = item.open {
        buttons = buttons.push(icon_button(
            "folder-open-symbolic",
            action.hint.as_str(),
            action,
        ));
    }
    if let Some(action) = item.remove {
        let armed = app.armed.as_deref() == Some(item.key);
        if armed && !action.confirm.is_empty() {
            meta = action.confirm.as_str();
        }
        let (name, tip, runs) = remove_look(action, armed);
        buttons = buttons.push(if runs {
            icon_button(name, tip, action)
        } else {
            button::icon(icon::from_name(name))
                .tooltip(tip)
                .on_press(Message::Arm(item.key.to_string()))
                .into()
        });
    }
    padded_control(
        row![
            icon::from_name(item.icon_name).size(16),
            column![
                text::body(item.title).wrapping(Wrapping::WordOrGlyph),
                text::caption(meta).wrapping(Wrapping::WordOrGlyph),
            ]
            .width(Length::Fill),
            buttons,
        ]
        .spacing(8)
        .align_y(Alignment::Center),
    )
    .into()
}

/// The icon, the tooltip and whether a press runs the command of the remove
/// button ACTION, which is ARMED when it was pressed lately. A button
/// with a confirm text asks twice (trash icon, then check mark with that
/// text); one without runs at once.
fn remove_look(action: &Action, armed: bool) -> (&'static str, &str, bool) {
    if action.confirm.is_empty() {
        ("user-trash-symbolic", action.hint.as_str(), true)
    } else if armed {
        ("object-select-symbolic", action.confirm.as_str(), true)
    } else {
        ("user-trash-symbolic", action.hint.as_str(), false)
    }
}

/// A button showing the icon NAME with the tooltip TIP that runs ACTION.
fn icon_button<'a>(name: &'static str, tip: &'a str, action: &Action) -> Element<'a, Message> {
    button::icon(icon::from_name(name))
        .tooltip(tip)
        .on_press(Message::Act(action.clone()))
        .into()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn remove(confirm: &str) -> Action {
        Action {
            hint: "Stops syncing this folder.".into(),
            confirm: confirm.into(),
            ..Action::default()
        }
    }

    #[test]
    fn a_remove_button_without_confirm_text_runs_at_once_with_its_hint() {
        let action = remove("");
        let look = remove_look(&action, false);
        assert_eq!(
            look,
            ("user-trash-symbolic", "Stops syncing this folder.", true)
        );
    }

    #[test]
    fn a_remove_button_with_confirm_text_asks_twice() {
        let action = remove("Press again to remove");
        assert_eq!(
            remove_look(&action, false),
            ("user-trash-symbolic", "Stops syncing this folder.", false)
        );
        assert_eq!(
            remove_look(&action, true),
            ("object-select-symbolic", "Press again to remove", true)
        );
    }
}
