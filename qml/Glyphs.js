// Glyphs.js: Nerd Font glyphs and text escaping for the QuickShell bar widgets.
// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

// Nerd Font glyphs (Material Design) for the bar icon and rows.
var ICON_CLOUD = "󰅟"
var ICON_ERROR = "󰧠"
var ICON_OFF = "󰅤"
var ICON_BACKUP = "󰁯"
var ICON_LOGIN = "󰌆"
var ICON_ADD = "󰐕"
var ICON_WEB = "󰖟"
var ICON_RESUME = "󰐊"
var ICON_PAUSE = "󰏤"
var ICON_SETTINGS = "󰒓"
var ICON_FOLDER = "󰉋"
var ICON_REMOVE = "󰆴"
var ICON_LOG = "󰉹"

// Glyph of each notice icon the shared core names (see notices.py).
var NOTICE = { error: ICON_ERROR, off: ICON_OFF, cloud: ICON_CLOUD }

// Glyph of each row that runs a button of the core's view, by keyboard target.
var ACTION = { login: ICON_LOGIN, addSync: ICON_ADD, addBackup: ICON_ADD, web: ICON_WEB, syncLog: ICON_LOG }

// Small badge drawn on the cloud for a state the shared core names.
function badgeGlyph(kind) {
  if (kind === "error" || kind === "warning" || kind === "missing") return "\uf12a"
  if (kind === "off" || kind === "stopped") return "\uf00d"
  if (kind === "paused") return "\uf04c"
  if (kind === "syncing") return "\uf021"
  if (kind === "unknown") return "\uf128"
  return "\uf00c"
}

// TEXT with "&", "<" and ">" escaped, for notification bodies, which the
// notification daemon renders as styled text.
function escapeMarkup(text) {
  return String(text || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}
