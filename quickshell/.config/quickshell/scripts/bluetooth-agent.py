#!/usr/bin/env python3
"""Answers BlueZ's pairing questions for the Bluetooth popover.

Prints one JSON object per line: {"id", "kind": "ready" | "confirm" | "show" | "cancel", "device", "code"}.
Reads answers as lines: "<id> yes" or "<id> no". Ends when its input closes.
"""
import json
import os
import secrets
import signal
import sys

REJECTED, CANCELED = "org.bluez.Error.Rejected", "org.bluez.Error.Canceled"
PATH = "/org/iro/BluetoothAgent"
XML = """<node><interface name="org.bluez.Agent1">
<method name="Release"/>
<method name="Cancel"/>
<method name="RequestPinCode"><arg type="o" direction="in"/><arg type="s" direction="out"/></method>
<method name="RequestPasskey"><arg type="o" direction="in"/><arg type="u" direction="out"/></method>
<method name="DisplayPinCode"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
<method name="DisplayPasskey"><arg type="o" direction="in"/><arg type="u" direction="in"/><arg type="q" direction="in"/></method>
<method name="RequestConfirmation"><arg type="o" direction="in"/><arg type="u" direction="in"/></method>
<method name="RequestAuthorization"><arg type="o" direction="in"/></method>
<method name="AuthorizeService"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
</interface></node>"""


def say(**what):
    print(json.dumps(what), flush=True)


class Agent:
    """The decisions, without D-Bus: `call` has ok(*values) and fail(error)."""

    def __init__(self, prop):
        self.prop = prop      # (device path, property name) -> value or None
        self.id = 0
        self.waiting = None   # the call the user hasn't answered

    def tell(self, kind, device, code=""):
        self.id += 1
        say(id=self.id, kind=kind, device=device, code=code)

    def cancel(self):
        if self.waiting:
            self.waiting.fail(CANCELED)
            self.waiting = None
        say(id=self.id, kind="cancel", device="", code="")

    def answer(self, line):
        number, _, word = line.strip().partition(" ")
        if not self.waiting or number != str(self.id):
            return   # it was about an older question
        call, self.waiting = self.waiting, None
        if word == "yes":
            call.ok()
        else:
            call.fail(REJECTED)

    def called(self, method, args, call):
        if method in ("RequestConfirmation", "RequestAuthorization"):
            if self.waiting:
                call.fail(REJECTED)
                return
            self.waiting = call
            self.tell("confirm", args[0], f"{args[1]:06d}" if len(args) > 1 else "")
        elif method == "DisplayPasskey":
            if args[2] == 0:   # it is called again for every key typed
                self.tell("show", args[0], f"{args[1]:06d}")
            call.ok()
        elif method == "DisplayPinCode":
            self.tell("show", args[0], args[1])
            call.ok()
        elif method == "RequestPinCode":   # devices older than Bluetooth 2.1
            pin = "0000"
            if self.prop(args[0], "Icon") == "input-keyboard":
                pin = f"{secrets.randbelow(10**6):06d}"
                self.tell("show", args[0], pin)
            call.ok(pin)
        elif method == "AuthorizeService" and self.prop(args[0], "Paired"):
            call.ok()
        elif method in ("Release", "Cancel"):
            self.cancel()
            call.ok()
        else:
            call.fail(REJECTED)


class Call:
    def __init__(self, invocation, variant):
        self.invocation, self.variant = invocation, variant

    def ok(self, *values):
        self.invocation.return_value(self.variant("(s)", values) if values else None)

    def fail(self, error):
        self.invocation.return_dbus_error(error, "The request was turned down")


def main():
    from gi.repository import Gio, GLib

    bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
    loop = GLib.MainLoop()

    def prop(path, name):
        try:
            return bus.call_sync("org.bluez", path, "org.freedesktop.DBus.Properties", "Get",
                                 GLib.Variant("(ss)", ("org.bluez.Device1", name)), None, 0, 2000).unpack()[0]
        except GLib.Error:
            return None

    agent = Agent(prop)
    try:
        # Any program on the system bus could call this object; only BlueZ may.
        owner = bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetNameOwner",
                              GLib.Variant("(s)", ("org.bluez",)), None, 0, 2000).unpack()[0]

        def called(_bus, sender, _path, _iface, method, params, invocation):
            call = Call(invocation, GLib.Variant)
            if sender == owner:
                agent.called(method, params.unpack(), call)
            else:
                call.fail(REJECTED)

        bus.register_object(PATH, Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], called, None, None)
        for method, args in (("RegisterAgent", GLib.Variant("(os)", (PATH, "DisplayYesNo"))),
                             ("RequestDefaultAgent", GLib.Variant("(o)", (PATH,)))):
            bus.call_sync("org.bluez", "/org/bluez", "org.bluez.AgentManager1", method, args, None, 0, 5000)
    except GLib.Error as e:
        sys.exit(f"bluetooth-agent: {e.message}")
    say(id=0, kind="ready", device="", code="")

    rest = b""

    def typed(fd, _condition):
        nonlocal rest
        data = os.read(fd, 4096)   # not readline: its buffer would hide a second line
        if not data:
            loop.quit()
            return False
        *lines, rest = (rest + data).split(b"\n")
        for line in lines:
            agent.answer(line.decode("utf-8", "replace"))
        return True

    GLib.io_add_watch(0, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, typed)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, loop.quit)
    loop.run()


if __name__ == "__main__":
    main()
