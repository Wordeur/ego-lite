# Browser request for a native tab palette

The current client owns the New Tab accelerator, the Space switcher and
the preview cache. In ego lite 0.6.6.28, `listTaskSpaces()` exposes recent
titles and ownership. `listTabs()` requires the selected, controlled Space.
The macOS scripting dictionary in `Contents/Resources/scripting.sdef` exposes
windows, their given names, tabs and active tab indices. It does not expose
a stable association with Space names or an image for every background tab.

The macOS launcher supplies a companion for the dedicated browser process.
It reads the scriptable windows on each invocation, with separate Apple
events for tab IDs, titles and URLs in each window. Without a tab closure
event or a recently closed list, it also compares foreground snapshots
every four seconds. This can miss short-lived tabs. An optional preview
can remember the foreground window, subject to screen capture permission.
On request the companion also lists Spaces in the named instance. It
reads tabs for agent-owned Spaces and recent titles for the others.
The companion now attempts to press a uniquely named card in the
macOS accessibility tree after opening the overview. This depends on
shortcut settings, exposed controls and Automation permission. It can
require manual selection and cannot disambiguate identical tabs.
On macOS 14 or later the user may opt into local Vision recognition of
visible captions when the accessibility tree lacks actionable cards.
This adds screen recording permission, up to two window captures and a
layout-dependent click. A supported browser operation would remove these
dependencies and cover off-screen, truncated and duplicate Space names.

Please provide a browser-side New Tab action with a compact default and
a persistent preview option. Populate it in the browser UI from a single
snapshot of open tabs across Spaces in this instance. Each row needs a
stable Space and tab ID, the Space title, page title, URL, favicon and an
optional cached tab thumbnail. Separate normal and private windows. Default to the active Space and
allow widening the scope to all Spaces. Include recently closed web tabs
with a browser-side restore action scoped to the original profile. Give
explicit web addresses precedence over search on confirmation.
Selecting a row should reveal that Space and tab without changing agent
ownership. A new search should use the originating Space and its profile.
Escape should leave the tab strip unchanged.

This would replace the companion, its macOS permissions and its shortcut
registration. The agent SDK would still require no tab enumeration across
unclaimed Spaces, CDP polling or additional saved state.

## Required activation for hidden Spaces

The all-Spaces palette must group the live tabs by Space. A click or Enter
must reveal the original Space and select its original tab in the current
browser instance. Do this without claiming the Space, creating another tab,
or changing its profile or proxy. The current native bindings list recent
titles for user-owned Spaces and provide no reveal operation.

Expose a read-only live tab inventory with stable Space ID and tab ID,
plus a native `revealTab(spaceId, tabId)` operation for the browser UI.
Return an unavailable result if the tab has closed. Keep private results
scoped to the originating private session.

The companion currently uses stable AppleScript window and tab IDs where
available. Resolving hidden Spaces by matching titles would be ambiguous
across profiles and add UI automation on every selection. The browser-side
operation would remove the overview shortcut, macOS Accessibility tree
traversal, tab snapshot polling and AppleScript activation bridge.
