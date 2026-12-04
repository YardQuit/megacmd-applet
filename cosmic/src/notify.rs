// notify.rs: desktop notifications through the freedesktop notification service.
// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::{HashMap, HashSet};
use std::time::Duration;

use cosmic::iced::futures::channel::mpsc::Sender;
use cosmic::iced::futures::{SinkExt, Stream, StreamExt, stream};
use tokio::sync::OnceCell;
use zbus::zvariant::Value;

use crate::model::{Notice, notice_icon};

/// How long shown notifications are watched for a click.
const WATCH: Duration = Duration::from_secs(30 * 60);

/// The session-bus connection, opened by the first notification and kept.
static CONNECTION: OnceCell<zbus::Connection> = OnceCell::const_new();

/// What the notification service reports back to the applet.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Event {
    /// A notification could not be shown, for this reason.
    Failed(String),
    /// A notification of the applet was clicked.
    Clicked,
}

/// The parts of `org.freedesktop.Notifications` the applet uses.
#[zbus::proxy(
    interface = "org.freedesktop.Notifications",
    default_service = "org.freedesktop.Notifications",
    default_path = "/org/freedesktop/Notifications"
)]
trait Notifications {
    /// Shows a notification and returns its ID.
    #[allow(clippy::too_many_arguments)]
    fn notify(
        &self,
        app_name: &str,
        replaces_id: u32,
        app_icon: &str,
        summary: &str,
        body: &str,
        actions: &[&str],
        hints: HashMap<&str, Value<'_>>,
        expire_timeout: i32,
    ) -> zbus::Result<u32>;

    /// Sent when the person picks an action of a notification.
    #[zbus(signal)]
    fn action_invoked(&self, id: u32, action_key: String) -> zbus::Result<()>;

    /// Sent when a notification goes away, however it ended.
    #[zbus(signal)]
    fn notification_closed(&self, id: u32, reason: u32) -> zbus::Result<()>;
}

/// A signal of the service that matters here.
enum Signal {
    /// The action KEY of notification ID was picked.
    Action(u32, String),
    /// Notification ID went away.
    Closed(u32),
}

/// The hints of a notification with URGENCY: "critical" or anything else for
/// normal.
fn hints(urgency: &str) -> HashMap<&'static str, Value<'static>> {
    let level: u8 = if urgency == "critical" { 2 } else { 1 };
    HashMap::from([("urgency", Value::from(level))])
}

/// TEXT with "&", "<" and ">" escaped, for a notification body, which the
/// notification service may read as markup.
fn escape_markup(text: &str) -> String {
    text.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
}

/// Shows NOTICES as desktop notifications, in order, with plain-text titles
/// and bodies, and watches them for up to [`WATCH`]. The stream yields
/// [`Event::Clicked`] when one is clicked and [`Event::Failed`] for each
/// that could not be shown, and ends when all are gone.
pub fn show(notices: Vec<Notice>) -> impl Stream<Item = Event> {
    cosmic::iced::stream::channel(4, async move |mut output| {
        if let Err(error) = run(notices, &mut output).await {
            let _ = output.send(Event::Failed(error.to_string())).await;
        }
    })
}

/// Shows NOTICES and reports clicks and failures to EVENTS.
async fn run(notices: Vec<Notice>, events: &mut Sender<Event>) -> zbus::Result<()> {
    let connection = CONNECTION
        .get_or_try_init(zbus::Connection::session)
        .await?;
    let proxy = NotificationsProxy::new(connection).await?;
    let actions = proxy
        .receive_action_invoked()
        .await?
        .filter_map(|signal| async move {
            let args = signal.args().ok()?;
            Some(Signal::Action(*args.id(), args.action_key().to_string()))
        });
    let closed = proxy
        .receive_notification_closed()
        .await?
        .filter_map(|signal| async move { Some(Signal::Closed(*signal.args().ok()?.id())) });
    let mut signals = std::pin::pin!(stream::select(actions, closed));

    let mut open = HashSet::new();
    for notice in &notices {
        let shown = proxy
            .notify(
                "MEGA",
                0,
                notice_icon(&notice.icon),
                &notice.title,
                &escape_markup(&notice.body),
                &["default", "Open"],
                hints(&notice.urgency),
                -1,
            )
            .await;
        match shown {
            Ok(id) => {
                open.insert(id);
            }
            Err(error) => {
                let _ = events.send(Event::Failed(error.to_string())).await;
            }
        }
    }
    let watch = async {
        while !open.is_empty() {
            match signals.next().await {
                Some(Signal::Action(id, key)) if key == "default" && open.contains(&id) => {
                    let _ = events.send(Event::Clicked).await;
                }
                Some(Signal::Closed(id)) => {
                    open.remove(&id);
                }
                Some(_) => {}
                None => break,
            }
        }
    };
    let _ = tokio::time::timeout(WATCH, watch).await;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bodies_are_shown_as_plain_text() {
        assert_eq!(escape_markup("a<b>&c"), "a&lt;b&gt;&amp;c");
    }

    #[test]
    fn critical_notices_get_the_highest_urgency() {
        assert_eq!(hints("critical")["urgency"], Value::from(2u8));
        assert_eq!(hints("normal")["urgency"], Value::from(1u8));
    }
}
