The security gate is wired into HomeShell. For hidden apps to be fully removed
from the existing drawer/search data source, filter the `apps` list using
`LauncherSecurityStore.instance.load().hiddenApps` before passing it into
AppDrawer and SwipeSearchOverlay. This is intentionally kept separate so the
installed-app inventory remains complete for Security Settings.
