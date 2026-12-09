// app.rs: the MEGA applet's state, messages and actions.
// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::HashSet;
use std::path::PathBuf;
use std::time::Duration;

use cosmic::Element;
use cosmic::app::Core;
use cosmic::app::Task;
use cosmic::cosmic_config::{Config as ConfigHelper, CosmicConfigEntry};
use cosmic::iced::platform_specific::shell::wayland::commands::popup::destroy_popup;
use cosmic::iced::{Subscription, time, window::Id};

use crate::config::Config;
use crate::model::{Action, Notice, View, panel_icon};
use crate::{core, notify, popup};

/// The applet's ID: its desktop file, settings and icon names.
pub const APP_ID: &str = "io.github.yardquit.MegaCmd";

/// Seconds between checks while the popup is open.
const OPEN_POLL_SECS: u64 = 3;
/// The fewest seconds between checks while the popup is closed.
const MIN_POLL_SECS: u64 = 10;
/// Seconds between checks while a guided dialog may be open.
const GUIDED_CHECK_SECS: u64 = 5;
/// How many checks follow the opening of a guided dialog (5 minutes).
const GUIDED_CHECKS: u32 = 60;
/// Seconds after an action until the second check.
const AFTER_ACTION_SECS: u64 = 2;
/// Seconds a remove button stays armed.
const ARM_SECS: u64 = 4;
/// Seconds an action's status note stays.
const STATUS_SECS: u64 = 4;

/// The applet: polls the shared core for MEGAcmd's state, shows it in the
/// panel icon and popup, runs the core's actions and shows the notifications
/// the core hands it. Polls every 3 seconds while the popup is open and every
/// `refresh_interval_sec` (at least 10) otherwise.
pub struct Applet {
    /// COSMIC's state of the applet.
    core: Core,
    /// The settings in use.
    pub(crate) config: Config,
    /// The last view the core printed.
    pub(crate) view: View,
    /// A short note about the last action; empty when there is none.
    pub(crate) action_status: String,
    /// Counts status notes, so only the latest one's timer clears it.
    status_generation: u64,
    /// The key of the sync or backup whose remove button is armed.
    pub(crate) armed: Option<String>,
    /// Counts arming, so only the latest arming's timer disarms.
    arm_generation: u64,
    /// The popup's window, while it is open.
    popup: Option<Id>,
    /// The preview name of the status run in progress, if one runs.
    status_running: Option<String>,
    /// Whether another status run is wanted when the current one ends.
    status_pending: bool,
    /// How many guided-dialog checks are left.
    guided_checks: u32,
    /// Whether the sync log is on; kept in memory only, off at the start.
    pub(crate) sync_log: bool,
    /// The actions running now, so the same one is not started twice.
    acting: HashSet<Vec<String>>,
}

/// What happens in the applet.
#[derive(Debug, Clone)]
pub enum Message {
    /// The panel icon was pressed: open or close the popup.
    TogglePopup,
    /// Open the popup unless it is open already.
    OpenPopup,
    /// The popup with this ID was closed.
    PopupClosed(Id),
    /// Ask the core for the state again.
    Refresh,
    /// A status run for the preview name (empty for the live state) ended.
    Status(String, Result<Box<View>, String>),
    /// Run this button of the core.
    Act(Action),
    /// The button's command ended.
    ActDone(Action, Result<String, String>),
    /// Show or hide the sync log.
    ToggleSyncLog,
    /// Check again while a guided dialog may be open.
    GuidedCheck,
    /// Arm the remove button of the row with this key.
    Arm(String),
    /// Disarm the remove button if it was armed by this arming.
    Disarm(u64),
    /// Clear the status note if it is still this one.
    ClearActionStatus(u64),
    /// A notification could not be shown, for this reason.
    NoticeFailed(String),
    /// The settings changed.
    ConfigChanged(Config),
}

impl Applet {
    /// An applet in COSMIC's state CORE with the settings CONFIG, showing
    /// the unknown state until the first status arrives.
    fn new(core: Core, config: Config) -> Self {
        Self {
            core,
            config,
            view: View::unknown(""),
            action_status: String::new(),
            status_generation: 0,
            armed: None,
            arm_generation: 0,
            popup: None,
            status_running: None,
            status_pending: false,
            guided_checks: 0,
            sync_log: false,
            acting: HashSet::new(),
        }
    }

    /// The core's folder, from the settings or the data folders.
    fn core_dir(&self) -> Option<PathBuf> {
        core::core_dir(&self.config.core_dir)
    }

    /// ARGS for the core's command line, after the MEGAcmd folder when one is set.
    fn core_args(&self, args: Vec<String>) -> Vec<String> {
        if self.config.megacmd_dir.is_empty() {
            return args;
        }
        std::iter::once(format!("--megacmd-dir={}", self.config.megacmd_dir))
            .chain(args)
            .collect()
    }

    /// Starts a status run, or, while one runs, has another run once it ends.
    fn refresh(&mut self) -> Task<Message> {
        self.refresh_for(self.popup.is_some())
    }

    /// Like [`Self::refresh`], for a popup that is open (POPUP_OPEN) or not.
    /// The popup's ID is set only once the surface exists, so opening it
    /// asks for the run itself.
    fn refresh_for(&mut self, popup_open: bool) -> Task<Message> {
        if self.status_running.is_some() {
            self.status_pending = true;
            return Task::none();
        }
        let preview = self.config.preview_name.clone();
        self.status_running = Some(preview.clone());
        self.status_pending = false;
        let call = core::status(
            self.core_dir(),
            self.core_args(self.status_args(popup_open)),
        );
        Task::perform(call, move |result| {
            cosmic::Action::App(Message::Status(preview, result.map(Box::new)))
        })
    }

    /// The `status` command line: the check limit, the saved state to show,
    /// the settings the core builds its buttons from, each only when set,
    /// and `--sync-log` while the popup is open (POPUP_OPEN) and the log is on.
    fn status_args(&self, popup_open: bool) -> Vec<String> {
        let config = &self.config;
        let mut args: Vec<String> = vec!["status".into(), "--timeout".into(), "20".into()];
        for (option, value) in [
            ("preview", &config.preview_name),
            ("terminal", &config.terminal),
            ("sync-folder", &config.sync_folder),
            ("backup-folder", &config.backup_folder),
        ] {
            if !value.is_empty() {
                args.push(format!("--{option}={value}"));
            }
        }
        if self.sync_log && popup_open {
            args.push("--sync-log".into());
        }
        args
    }

    /// Takes the result of the status run for PREVIEW: shows it unless the
    /// preview setting changed meanwhile, and starts a wanted run.
    fn status_done(&mut self, preview: String, result: Result<Box<View>, String>) -> Task<Message> {
        self.status_running = None;
        let mut tasks = Vec::new();
        if preview == self.config.preview_name {
            match result {
                Ok(mut view) => {
                    let notices = std::mem::take(&mut view.notices);
                    self.view = *view;
                    if !notices.is_empty() {
                        tasks.push(self.notify(notices));
                    }
                }
                Err(error) => self.view = View::unknown(error),
            }
        } else {
            self.status_pending = true;
        }
        if self.status_pending {
            tasks.push(self.refresh());
        }
        Task::batch(tasks)
    }

    /// Shows TEXT as the status note for a few seconds.
    fn show_status(&mut self, text: String) -> Task<Message> {
        self.action_status = text;
        self.status_generation += 1;
        later(
            STATUS_SECS,
            Message::ClearActionStatus(self.status_generation),
        )
    }

    /// Runs the core's command line of BUTTON, unless buttons are off (a
    /// saved state is shown) or the same command runs already.
    fn act(&mut self, button: Action) -> Task<Message> {
        self.armed = None;
        self.arm_generation += 1;
        if !self.view.actions_off.is_empty() {
            return self.show_status(self.view.actions_off.clone());
        }
        if !self.acting.insert(button.args.clone()) {
            return Task::none();
        }
        let call = core::run(self.core_dir(), self.core_args(button.args.clone()));
        Task::perform(call, move |result| {
            cosmic::Action::App(Message::ActDone(button, result))
        })
    }

    /// Shows NOTICES as desktop notifications; a click opens the popup.
    fn notify(&self, notices: Vec<Notice>) -> Task<Message> {
        Task::run(notify::show(notices), |event| {
            cosmic::Action::App(match event {
                notify::Event::Clicked => Message::OpenPopup,
                notify::Event::Failed(error) => Message::NoticeFailed(error),
            })
        })
    }

    /// Opens the popup and checks the state.
    fn open_popup(&mut self) -> Task<Message> {
        let open = cosmic::surface::surface_task(cosmic::surface::action::app_popup(
            |_| Default::default(),
            |app: &mut Self| {
                let id = Id::unique();
                app.popup = Some(id);
                app.core.applet.get_popup_settings(
                    app.core.main_window_id().unwrap(),
                    id,
                    None,
                    None,
                    None,
                )
            },
            None,
        ));
        Task::batch([open, self.refresh_for(true)])
    }
}

/// A task that hands back MESSAGE after SECONDS.
fn later(seconds: u64, message: Message) -> Task<Message> {
    Task::perform(
        async move { tokio::time::sleep(Duration::from_secs(seconds)).await },
        move |()| cosmic::Action::App(message),
    )
}

impl cosmic::Application for Applet {
    type Executor = cosmic::SingleThreadExecutor;
    type Flags = ();
    type Message = Message;
    const APP_ID: &'static str = APP_ID;

    fn core(&self) -> &Core {
        &self.core
    }

    fn core_mut(&mut self) -> &mut Core {
        &mut self.core
    }

    fn init(core: Core, _flags: Self::Flags) -> (Self, Task<Message>) {
        let config = ConfigHelper::new(APP_ID, Config::VERSION)
            .map(|helper| Config::get_entry(&helper).unwrap_or_else(|(_, config)| config))
            .unwrap_or_default();
        let mut applet = Self::new(core, config);
        let task = applet.refresh();
        (applet, task)
    }

    fn on_close_requested(&self, id: Id) -> Option<Message> {
        Some(Message::PopupClosed(id))
    }

    fn subscription(&self) -> Subscription<Message> {
        let seconds = if self.popup.is_some() {
            OPEN_POLL_SECS
        } else {
            self.config.refresh_interval_sec.max(MIN_POLL_SECS)
        };
        let mut subscriptions = vec![
            time::every(Duration::from_secs(seconds)).map(|_| Message::Refresh),
            self.core
                .watch_config::<Config>(APP_ID)
                .map(|update| Message::ConfigChanged(update.config)),
        ];
        if self.guided_checks > 0 {
            subscriptions.push(
                time::every(Duration::from_secs(GUIDED_CHECK_SECS)).map(|_| Message::GuidedCheck),
            );
        }
        Subscription::batch(subscriptions)
    }

    fn update(&mut self, message: Message) -> Task<Message> {
        match message {
            Message::TogglePopup => {
                if let Some(id) = self.popup.take() {
                    return destroy_popup(id);
                }
                return self.open_popup();
            }
            Message::OpenPopup => {
                if self.popup.is_none() {
                    return self.open_popup();
                }
            }
            Message::PopupClosed(id) => {
                if self.popup == Some(id) {
                    self.popup = None;
                }
            }
            Message::Refresh => return self.refresh(),
            Message::Status(preview, result) => return self.status_done(preview, result),
            Message::Act(button) => return self.act(button),
            Message::ActDone(button, result) => {
                self.acting.remove(&button.args);
                let mut tasks = Vec::new();
                if button.refresh {
                    tasks.push(self.refresh());
                    tasks.push(later(AFTER_ACTION_SECS, Message::Refresh));
                }
                match result {
                    Ok(_) if button.dialog => self.guided_checks = GUIDED_CHECKS,
                    Ok(_) => {}
                    Err(error) => tasks.push(self.show_status(error)),
                }
                return Task::batch(tasks);
            }
            Message::ToggleSyncLog => {
                self.sync_log = !self.sync_log;
                return self.refresh();
            }
            Message::GuidedCheck => {
                self.guided_checks = self.guided_checks.saturating_sub(1);
                return self.refresh();
            }
            Message::Arm(key) => {
                if !self.view.actions_off.is_empty() {
                    return self.show_status(self.view.actions_off.clone());
                }
                self.armed = Some(key);
                self.arm_generation += 1;
                return later(ARM_SECS, Message::Disarm(self.arm_generation));
            }
            Message::Disarm(generation) => {
                if generation == self.arm_generation {
                    self.armed = None;
                }
            }
            Message::ClearActionStatus(generation) => {
                if generation == self.status_generation {
                    self.action_status.clear();
                }
            }
            Message::NoticeFailed(error) => {
                eprintln!("Could not show a notification: {error}");
                return self.show_status(format!("Could not show a notification: {error}"));
            }
            Message::ConfigChanged(config) => {
                self.config = config;
                return self.refresh();
            }
        }
        Task::none()
    }

    fn view(&self) -> Element<'_, Message> {
        self.core
            .applet
            .icon_button(panel_icon(&self.view.kind, self.view.attention))
            .on_press_down(Message::TogglePopup)
            .into()
    }

    fn view_window(&self, _id: Id) -> Element<'_, Message> {
        popup::view(self)
    }

    fn style(&self) -> Option<cosmic::iced::theme::Style> {
        Some(cosmic::applet::style())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use cosmic::Application;

    /// An applet showing the saved state PREVIEW (empty for the live state).
    fn applet(preview: &str) -> Applet {
        Applet::new(
            Core::default(),
            Config {
                preview_name: preview.into(),
                ..Config::default()
            },
        )
    }

    /// A readable view of the state KIND.
    fn view(kind: &str) -> View {
        View {
            ok: true,
            kind: kind.into(),
            ..View::default()
        }
    }

    #[test]
    fn the_start_view_is_unknown() {
        let applet = applet("");
        assert_eq!(applet.view.kind, "unknown");
        assert!(applet.view.actions.offer.is_none());
    }

    #[test]
    fn one_status_run_at_a_time_and_one_more_after_it() {
        let mut applet = applet("");
        let _ = applet.update(Message::Refresh);
        let _ = applet.update(Message::Refresh);
        let _ = applet.update(Message::Refresh);
        assert_eq!(applet.status_running.as_deref(), Some(""));
        assert!(applet.status_pending);
        let _ = applet.update(Message::Status(String::new(), Ok(Box::new(view("paused")))));
        assert_eq!(applet.view.kind, "paused");
        assert_eq!(applet.status_running.as_deref(), Some(""));
        assert!(!applet.status_pending);
        let _ = applet.update(Message::Status(String::new(), Ok(Box::new(view("synced")))));
        assert_eq!(applet.status_running, None);
    }

    #[test]
    fn a_result_for_another_mode_is_dropped() {
        let mut applet = applet("");
        let _ = applet.update(Message::Refresh);
        applet.config.preview_name = "errors".into();
        let _ = applet.update(Message::Status(String::new(), Ok(Box::new(view("paused")))));
        assert_eq!(applet.view.kind, "unknown");
        assert_eq!(applet.status_running.as_deref(), Some("errors"));
    }

    #[test]
    fn a_core_that_cannot_run_shows_the_unknown_state() {
        let mut applet = applet("");
        let _ = applet.update(Message::Refresh);
        let _ = applet.update(Message::Status(String::new(), Err("No python3".into())));
        assert_eq!(applet.view.kind, "unknown");
        assert_eq!(applet.view.kind_text, "No python3");
    }

    /// A button running the core command ARGS.
    fn button(args: &[&str], dialog: bool) -> Action {
        Action {
            args: args.iter().map(|arg| arg.to_string()).collect(),
            dialog,
            ..Action::default()
        }
    }

    #[test]
    fn the_same_action_does_not_run_twice_at_once() {
        let mut applet = applet("");
        let toggle = button(&["toggle-all"], false);
        let _ = applet.update(Message::Act(toggle.clone()));
        let _ = applet.update(Message::Act(toggle.clone()));
        assert_eq!(applet.acting.len(), 1);
        let _ = applet.update(Message::ActDone(toggle.clone(), Ok(String::new())));
        assert!(applet.acting.is_empty());
        let _ = applet.update(Message::Act(toggle));
        assert_eq!(applet.acting.len(), 1);
    }

    #[test]
    fn a_failed_action_leaves_its_reason() {
        let mut applet = applet("");
        let failed = Err("Nobody is logged in".into());
        let _ = applet.update(Message::ActDone(button(&[], false), failed));
        assert_eq!(applet.action_status, "Nobody is logged in");
    }

    #[test]
    fn a_later_arming_is_not_cut_short_by_an_earlier_timer() {
        let mut applet = applet("");
        let _ = applet.update(Message::Arm("a".into()));
        let first = applet.arm_generation;
        let _ = applet.update(Message::Arm("b".into()));
        let _ = applet.update(Message::Arm("a".into()));
        let _ = applet.update(Message::Disarm(first));
        assert_eq!(applet.armed.as_deref(), Some("a"));
        let _ = applet.update(Message::Disarm(applet.arm_generation));
        assert_eq!(applet.armed, None);
    }

    #[test]
    fn confirming_a_removal_disarms_and_runs_it() {
        let mut applet = applet("");
        let remove = button(&["remove-sync", "AbC1"], false);
        let _ = applet.update(Message::Arm("a".into()));
        let _ = applet.update(Message::Act(remove.clone()));
        assert_eq!(applet.armed, None);
        assert!(applet.acting.contains(&remove.args));
    }

    #[test]
    fn a_later_status_note_outlives_an_earlier_timer() {
        let mut applet = applet("");
        let _ = applet.update(Message::NoticeFailed("first".into()));
        let first = applet.status_generation;
        let _ = applet.update(Message::NoticeFailed("second".into()));
        let _ = applet.update(Message::ClearActionStatus(first));
        assert!(applet.action_status.ends_with("second"));
        let _ = applet.update(Message::ClearActionStatus(applet.status_generation));
        assert!(applet.action_status.is_empty());
    }

    #[test]
    fn a_dialog_that_ended_well_starts_the_checks() {
        let mut applet = applet("");
        let dialog = button(&["guided", "mega-add-sync", "--", "/"], true);
        let _ = applet.update(Message::ActDone(dialog.clone(), Err("closed".into())));
        assert_eq!(applet.guided_checks, 0);
        let _ = applet.update(Message::ActDone(dialog, Ok(String::new())));
        assert_eq!(applet.guided_checks, GUIDED_CHECKS);
        let _ = applet.update(Message::GuidedCheck);
        assert_eq!(applet.guided_checks, GUIDED_CHECKS - 1);
    }

    #[test]
    fn a_plain_button_starts_no_checks() {
        let mut applet = applet("");
        let plain = button(&["pause", "s1"], false);
        let _ = applet.update(Message::ActDone(plain, Ok(String::new())));
        assert_eq!(applet.guided_checks, 0);
    }

    #[test]
    fn status_gets_the_settings_that_are_set() {
        let mut applet = applet("errors");
        applet.config.terminal = "foot -e".into();
        applet.config.sync_folder = "/".into();
        applet.config.backup_folder.clear();
        assert_eq!(
            applet.status_args(false),
            [
                "status",
                "--timeout",
                "20",
                "--preview=errors",
                "--terminal=foot -e",
                "--sync-folder=/"
            ]
            .map(String::from)
        );
    }

    #[test]
    fn the_sync_log_is_asked_for_only_while_the_popup_is_open_and_it_is_on() {
        let mut applet = applet("syncing");
        let flag = "--sync-log".to_string();
        assert!(!applet.status_args(false).contains(&flag));
        let _ = applet.update(Message::ToggleSyncLog);
        assert!(applet.sync_log);
        assert!(!applet.status_args(false).contains(&flag));
        applet.popup = Some(Id::unique());
        assert!(applet.status_args(applet.popup.is_some()).contains(&flag));
        let _ = applet.update(Message::ToggleSyncLog);
        assert!(!applet.sync_log && !applet.status_args(true).contains(&flag));
    }

    #[test]
    fn the_first_check_of_an_opening_popup_asks_for_the_log() {
        let mut applet = applet("syncing");
        applet.sync_log = true;
        assert!(applet.popup.is_none());
        assert!(applet.status_args(true).contains(&"--sync-log".to_string()));
    }

    #[test]
    fn a_button_that_leaves_the_state_alone_starts_no_check() {
        let mut applet = applet("");
        let quiet = Action {
            refresh: false,
            ..button(&["open-folder", "/x"], false)
        };
        let _ = applet.update(Message::ActDone(quiet, Ok(String::new())));
        assert!(applet.status_running.is_none());
        let _ = applet.update(Message::ActDone(
            button(&["pause", "s1"], false),
            Ok(String::new()),
        ));
        assert!(applet.status_running.is_some());
    }

    #[test]
    fn the_megacmd_folder_goes_first_as_one_token() {
        let mut applet = applet("");
        applet.config.megacmd_dir = "/opt/megacmd".into();
        assert_eq!(
            applet.core_args(vec!["pause-all".into()]),
            ["--megacmd-dir=/opt/megacmd", "pause-all"].map(String::from)
        );
    }

    #[test]
    fn buttons_are_refused_while_the_view_says_they_are_off() {
        let mut applet = applet("errors");
        applet.view.actions_off = "Preview: actions are off".into();
        let _ = applet.update(Message::Act(button(&["pause-all"], true)));
        assert!(applet.acting.is_empty());
        assert_eq!(applet.guided_checks, 0);
        assert_eq!(applet.action_status, "Preview: actions are off");
    }

    #[test]
    fn remove_is_not_armed_while_buttons_are_off() {
        let mut applet = applet("errors");
        applet.view.actions_off = "Preview: actions are off".into();
        let _ = applet.update(Message::Arm("a".into()));
        assert_eq!(applet.armed, None);
        assert_eq!(applet.action_status, "Preview: actions are off");
    }
}
