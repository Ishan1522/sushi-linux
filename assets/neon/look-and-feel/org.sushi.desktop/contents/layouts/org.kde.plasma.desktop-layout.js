// Vertical panel on the left edge. Plasma runs this only when the desktop
// layout is reset, because it replaces any panels the user already has.
const panel = new Panel;
panel.location = "left";
panel.height = 2 * Math.ceil(gridUnit * 2.5 / 2) + 12;

panel.addWidget("org.kde.plasma.kickoff");

const tasks = panel.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "preferred://browser",
    "preferred://filemanager",
    "applications:org.kde.konsole.desktop",
    "applications:systemsettings.desktop"
]);

panel.addWidget("org.kde.plasma.marginsseparator");
panel.addWidget("org.kde.plasma.systemtray");
panel.addWidget("org.kde.plasma.digitalclock");

for (const desktop of desktopsForActivity(currentActivity())) {
    desktop.wallpaperPlugin = "org.kde.image";
}
