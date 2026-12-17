import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import call, patch

import provision as uim


def card(slot, aid):
    if not aid:
        return f"Slot [{slot}]:\n\tCard state: 'error: no-atr-received (3)'\n"
    return f"""Slot [{slot}]:
    Card state: 'present'
    Application [1]:
        Application type:  'isim (5)'
        Application ID:
            DE:AD
    Application [2]:
        Application type:  'usim (2)'
        Application state: 'detected'
        Application ID:
            {aid}
"""


class ProvisionTest(unittest.TestCase):
    def setUp(self):
        self.now = 0
        self.cards = ["a0:01", "A0:02"]
        self.sessions = {}
        self.changes = []
        state = Path(self.enterContext(TemporaryDirectory()))
        self.enterContext(patch.object(uim, "PREFERENCE", state / "primary"))
        self.standby = self.enterContext(patch.object(uim, "primary_only"))
        self.enterContext(patch.object(uim, "qmi", self.qmi))
        self.enterContext(patch.object(uim.time, "sleep", self.advance))
        self.enterContext(patch.object(uim.time, "monotonic", lambda: self.now))

    def advance(self, seconds):
        self.now += seconds

    def qmi(self, option):
        if option == "--uim-get-card-status":
            return "".join(
                f"\t{role.title()} GW:   slot '{slot}', application '{app}'\n"
                for role, (slot, app) in self.sessions.items()
            ) + "".join(card(i, aid) for i, aid in enumerate(self.cards, 1))

        params = dict(item.split("=") for item in option.split("=", 1)[1].split(","))
        role = params["session-type"].split("-")[0]
        self.changes.append((role, params["activate"]))
        if params["activate"] == "no":
            del self.sessions[role]
        else:
            self.assertEqual(role, "primary")
            slot = int(params["slot"])
            self.assertEqual(self.cards[slot - 1].replace(":", ""), params["aid"])
            self.sessions[role] = (slot, 2)

    def check_primary(self, expected, request=None):
        self.assertEqual(uim.provision(request), expected)
        self.assertEqual(self.sessions, {"primary": (expected, 2)})

    def test_empty(self):
        self.cards = [None, None]
        self.assertIsNone(uim.provision())
        self.assertFalse(self.changes)
        self.standby.assert_not_called()

    def test_single_card(self):
        for slot, cards, sessions in [
            (1, ["A0:01", None], {}),
            (2, [None, "A0:02"], {}),
            (2, [None, "A0:02"], {"primary": (2, 1)}),
        ]:
            with self.subTest(slot=slot, sessions=sessions):
                self.cards, self.sessions = cards, sessions
                self.check_primary(slot)
                self.standby.assert_called_with()

    def test_two_cards_and_restart(self):
        self.check_primary(1)
        self.check_primary(1)
        self.assertEqual(len(self.changes), 1)

    def test_upgrade_from_dual_standby(self):
        self.sessions = {"primary": (2, 2), "secondary": (1, 2)}
        self.check_primary(2)
        self.assertEqual(self.changes, [("secondary", "no")])
        self.standby.assert_called_once_with()

    def test_promote_secondary(self):
        self.sessions = {"primary": (1, 2), "secondary": (2, 2)}
        self.check_primary(2, request=2)
        self.assertEqual(self.changes, [("secondary", "no"), ("primary", "no"), ("primary", "yes")])
        self.standby.assert_not_called()

    def test_switch_and_reboot(self):
        self.sessions = {"primary": (1, 2)}
        for slot in (2, 1):
            self.check_primary(slot, request=slot)
            self.sessions = {"primary": (3 - slot, 2)}
            self.check_primary(slot)

    def test_missing_target_keeps_primary(self):
        self.cards[1] = None
        self.sessions = {"primary": (1, 2)}
        with self.assertRaises(RuntimeError):
            uim.provision(2)
        self.assertFalse(self.changes)
        self.assertFalse(uim.PREFERENCE.exists())

    def test_missing_preferred_card(self):
        uim.provision(2)
        self.cards[1] = None
        self.check_primary(1)
        self.cards[1] = "A0:02"
        self.check_primary(2)

    def test_switch_failure_restores_primary(self):
        self.sessions = {"primary": (1, 2)}

        def reject_second(option):
            if "slot=2" in option:
                raise subprocess.CalledProcessError(1, "qmicli")
            return self.qmi(option)

        with patch.object(uim, "qmi", reject_second), self.assertRaises(RuntimeError):
            uim.provision(2)
        self.assertEqual(self.sessions, {"primary": (1, 2)})
        self.assertFalse(uim.PREFERENCE.exists())

    def test_existing_primary_and_removal(self):
        self.sessions = {"primary": (2, 2)}
        self.check_primary(2)
        self.cards[1] = None
        self.check_primary(1)

    def test_keep_provisioned_usim_among_multiple_apps(self):
        text = "Primary GW:   slot '1', application '1'\n" + card(1, "A0:01").replace(
            "isim", "usim"
        )
        with patch.object(uim, "qmi", return_value=text):
            self.assertEqual(uim.status()[0], {1: uim.App(1, 1, "DEAD")})

    def test_invalid_application_id_is_pending(self):
        for aid in ("A0:1", "::", "GG"):
            with patch.object(uim, "qmi", return_value=card(1, aid)):
                self.assertEqual(uim.status(), ({}, {}, True))

    def test_late_card_or_application(self):
        first = card(1, "A0:01")
        second = card(2, "A0:02")
        timeout = subprocess.TimeoutExpired("qmicli", 10)
        for readings in (
            [first] * 6 + [timeout] + [first] * 17,
            [first + second.replace("usim", "isim")] * 24,
        ):
            with patch.object(uim, "qmi", side_effect=readings + [first + second]):
                self.assertEqual(set(uim.discover()[0]), {1, 2})

    def test_disappearing_card(self):
        with patch.object(uim, "qmi", side_effect=[card(1, "A0:01")] + [card(1, None)] * 30):
            self.assertIsNone(uim.provision())
        self.assertFalse(self.changes)

    def test_rejected_standby(self):
        self.sessions = {"primary": (1, 2), "secondary": (2, 2)}
        self.standby.side_effect = RuntimeError("unsupported")
        self.check_primary(1)

    def test_unconfirmed_changes(self):
        for sessions in ({}, {"primary": (1, 2), "secondary": (2, 2)}):
            self.sessions = sessions
            with patch.object(uim, "change"), self.assertRaises(RuntimeError):
                uim.provision()


class StandbyTest(unittest.TestCase):
    def test_qrtr_reply(self):
        reply = bytes.fromhex("02 0100 5c00 1200 02 0400 00000000 15 0800 0300000000000000")
        with patch.object(uim.socket, "socket") as socket:
            client = socket.return_value.__enter__.return_value
            client.recvfrom.return_value = (reply, (0, 54))
            self.assertEqual(uim.nas(54, 0x5C)[0x15], (3).to_bytes(8, "little"))
            client.sendto.assert_called_once_with(bytes.fromhex("00 0100 5c00 0000"), (0, 54))
            for invalid in (
                b"",
                reply[:-1],
                reply.replace(b"\x5c", b"\x4b"),
                bytes.fromhex("02 0100 5c00 0900 02 0400 00000000 15 08"),
                bytes.fromhex("02 0100 5c00 0b00 02 0400 00000000 15 0800 01"),
            ):
                client.recvfrom.return_value = (invalid, (0, 54))
                with self.assertRaises(RuntimeError):
                    uim.nas(54, 0x5C)

    def test_configure_and_verify(self):
        rows = "3 1 0 1 99 NAS\n3 1 0 0 54 NAS"
        primary = {0x15: (1).to_bytes(8, "little")}
        replies = [primary, {0x15: (3).to_bytes(8, "little")}, {}, primary]
        with (
            patch.object(uim.subprocess, "check_output", return_value=rows),
            patch.object(uim.time, "sleep"),
            patch.object(uim, "nas", side_effect=replies) as nas,
        ):
            uim.primary_only()
            nas.assert_called_once_with(54, 0x5C)
            uim.primary_only()
            get = call(54, 0x5C)
            set_mask = call(54, 0x4B, bytes.fromhex("10 0100 05 14 0800 0100000000000000"))
            self.assertEqual(nas.call_args_list, [get, get, set_mask, get])


if __name__ == "__main__":
    unittest.main()
