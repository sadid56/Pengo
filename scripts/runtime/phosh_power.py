"""Expose window brightness to Phosh on its private session bus."""
import os
import sys
try:
    from gi.repository import Gio, GLib
except (ImportError, ValueError):
    sys.exit("[phosh] Python GI unavailable. Hold keyboard button for brightness.")

NAME = "org.gnome.SettingsDaemon.Power"
PATH = "/org/gnome/SettingsDaemon/Power"
SCREEN = NAME + ".Screen"
INFO = Gio.DBusNodeInfo.new_for_xml(f"""
<node><interface name="{SCREEN}">
  <property name="Brightness" type="i" access="readwrite"/>
  <method name="StepUp"><arg type="i" direction="out"/></method>
  <method name="StepDown"><arg type="i" direction="out"/></method>
</interface></node>""")
level = int(os.getenv("LM_BRIGHTNESS", "50"))


def change(bus, value):
    global level
    level = max(1, min(100, value))
    # Only a percentage crosses the boundary. No Android settings permission.
    filename = f"/tmp/lm-brightness-{level}"
    os.close(os.open(filename, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600))
    os.unlink(filename)
    bus.emit_signal(None, PATH, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                    GLib.Variant("(sa{sv}as)", (SCREEN, {"Brightness": GLib.Variant("i", level)}, [])))
    return True


def method(bus, sender, path, interface, name, params, invocation):
    change(bus, level + (5 if name == "StepUp" else -5))
    invocation.return_value(GLib.Variant("(i)", (level,)))


bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
bus.register_object(PATH, INFO.interfaces[0], method,
                    lambda *_: GLib.Variant("i", level),
                    lambda connection, sender, path, interface, key, value:
                        change(connection, value.get_int32()))
reply = bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus",
                      "org.freedesktop.DBus", "RequestName",
                      GLib.Variant("(su)", (NAME, 4)), None, Gio.DBusCallFlags.NONE, 2000, None)
if reply.unpack()[0] != 1:
    sys.exit("Power service already active")
print("[phosh] Window brightness ready", flush=True)
loop = GLib.MainLoop()
parent = os.getppid()


def check_parent():
    if os.getppid() != parent:
        loop.quit()
        return False
    return True


GLib.timeout_add_seconds(3, check_parent)
loop.run()
