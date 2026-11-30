"""The decisions of the Bluetooth pairing helper, without D-Bus."""
import contextlib
import importlib.util
import io
import json
import pathlib
import sys
import unittest

sys.dont_write_bytecode = True
SCRIPT = pathlib.Path(__file__).parent.parent / "quickshell/.config/quickshell/scripts/bluetooth-agent.py"
spec = importlib.util.spec_from_file_location("bluetooth_agent", SCRIPT)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)


class Call:
    def __init__(self):
        self.got = None

    def ok(self, *values):
        self.got = ("ok", *values)

    def fail(self, error):
        self.got = ("fail", error)


class AgentTest(unittest.TestCase):
    def setUp(self):
        self.props = {}
        self.agent = mod.Agent(lambda path, name: self.props.get(name))

    def ask(self, method, *args):
        call, out = Call(), io.StringIO()
        with contextlib.redirect_stdout(out):
            self.agent.called(method, args, call)
        return call, [json.loads(line) for line in out.getvalue().splitlines()]

    def test_confirmation_waits_for_yes(self):
        call, said = self.ask("RequestConfirmation", "/d", 42)
        self.assertEqual(said, [{"id": 1, "kind": "confirm", "device": "/d", "code": "000042"}])
        self.assertIsNone(call.got)
        self.agent.answer("1 yes\n")
        self.assertEqual(call.got, ("ok",))

    def test_anything_but_yes_is_no(self):
        for word in ("no", "", "yes please"):
            call, said = self.ask("RequestConfirmation", "/d", 1)
            self.agent.answer(f"{said[0]['id']} {word}")
            self.assertEqual(call.got, ("fail", mod.REJECTED))

    def test_answer_to_an_older_question_is_ignored(self):
        self.ask("RequestConfirmation", "/d", 1)
        self.agent.answer("1 no")
        call, _ = self.ask("RequestConfirmation", "/d", 2)
        self.agent.answer("1 yes")
        self.assertIsNone(call.got)

    def test_second_question_while_one_waits_is_rejected(self):
        first, _ = self.ask("RequestConfirmation", "/d", 1)
        second, said = self.ask("RequestAuthorization", "/e")
        self.assertEqual((first.got, second.got, said), (None, ("fail", mod.REJECTED), []))

    def test_cancel_ends_the_question(self):
        call, _ = self.ask("RequestConfirmation", "/d", 1)
        _, said = self.ask("Cancel")
        self.assertEqual(call.got, ("fail", mod.CANCELED))
        self.assertEqual(said[0]["kind"], "cancel")

    def test_passkey_is_shown_once_while_typing(self):
        self.assertEqual(self.ask("DisplayPasskey", "/d", 7, 0)[1][0]["code"], "000007")
        self.assertEqual(self.ask("DisplayPasskey", "/d", 7, 1)[1], [])

    def test_old_devices_get_0000_and_old_keyboards_a_random_code(self):
        self.assertEqual(self.ask("RequestPinCode", "/d")[0].got, ("ok", "0000"))
        self.props["Icon"] = "input-keyboard"
        call, said = self.ask("RequestPinCode", "/d")
        self.assertEqual(call.got, ("ok", said[0]["code"]))
        self.assertEqual(len(said[0]["code"]), 6)

    def test_only_paired_devices_may_use_a_service(self):
        self.assertEqual(self.ask("AuthorizeService", "/d", "uuid")[0].got, ("fail", mod.REJECTED))
        self.props["Paired"] = True
        self.assertEqual(self.ask("AuthorizeService", "/d", "uuid")[0].got, ("ok",))


if __name__ == "__main__":
    unittest.main()
