// One-off Plasma layout update (runs once per user): adds the temperature widget to the bottom panel before the tray.
var p = panels().filter(function (x) { return x.location == "bottom"; })[0] || panels()[0];
if (p && p.widgets("org.switch.temperature").length == 0) {
    var w = p.addWidget("org.switch.temperature");
    var tray = p.widgets("org.kde.plasma.systemtray")[0];
    p.currentConfigGroup = ["General"];
    var order = p.widgetIds.filter(function (id) { return id != w.id; });
    var i = tray ? order.indexOf(tray.id) : -1;
    if (i < 0) i = order.length;
    order.splice(i, 0, w.id);
    p.writeConfig("AppletOrder", order.join(";"));
}
