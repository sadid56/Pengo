"""Publish only whether the focused Linux control accepts keyboard input."""
import os

flag = "/tmp/lm-typing-focus"


def publish(active):
    try:
        if active:
            os.close(os.open(flag, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600))
        else:
            os.unlink(flag)
    except (FileExistsError, FileNotFoundError):
        pass


def main():
    try:
        import gi
        gi.require_version("Atspi", "2.0")
        from gi.repository import Atspi, GLib
    except (ImportError, ValueError):
        print("[keyboard] Focus service unavailable. Tap with three fingers.", flush=True)
        return
    parent = os.getppid()
    Atspi.init()
    current = None

    def focus(event, *_):
        nonlocal current
        if not event.detail1:
            if current == event.source:
                current = None
                publish(False)
            return
        current = event.source
        try:
            publish(current.get_role() == Atspi.Role.TERMINAL or
                    current.get_state_set().contains(Atspi.StateType.EDITABLE))
        except GLib.Error:
            publish(False)

    def alive():
        if os.getppid() != parent:
            Atspi.event_quit()
            return False
        return True

    listener = Atspi.EventListener.new(focus, None)
    listener.register("object:state-changed:focused")
    GLib.timeout_add_seconds(3, alive)
    Atspi.event_main()


if __name__ == "__main__":
    main()
