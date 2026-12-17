"""Provision Vayu's primary GW session at boot and on SIM slot changes."""

import re
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path
from typing import NamedTuple

PREFERENCE = Path("/var/lib/vayu-uim/primary")


class App(NamedTuple):
    slot: int
    index: int
    aid: str

    @property
    def session(self):
        return self.slot, self.index


def sections(text, label):
    parts = re.split(rf"(?m)^[ \t]*{label} \[(\d+)\]", text)
    return zip(map(int, parts[1::2]), parts[2::2])


def qmi(option):
    return subprocess.check_output(["qmicli", "-pd", "qrtr://0", option], text=True, timeout=10)


def status():
    text = qmi("--uim-get-card-status")
    sessions = {
        role.lower(): (int(slot), int(index))
        for role, slot, index in re.findall(
            r"(Primary|Secondary) GW:\s+slot '(\d+)', application '(\d+)'", text
        )
    }
    apps = {}
    pending = False
    for slot, card in sections(text, "Slot"):
        if slot not in (1, 2) or "Card state: 'present'" not in card:
            continue
        for index, app in sections(card, "Application"):
            if not re.search(r"Application type:\s+'usim\b", app):
                continue
            aid = re.search(r"(?m)Application ID:\s*\n[ \t]*([0-9a-fA-F:]+)[ \t]*$", app)
            value = aid and aid[1].replace(":", "")
            if value and len(value) % 2 == 0:
                apps[slot] = App(slot, index, value)
                if (slot, index) in sessions.values():
                    break
        pending |= slot not in apps
    return apps, sessions, pending


def discover():
    # Allow 40s for an empty slot to enumerate, 110s for a known card without a USIM.
    previous = None
    deadline = time.monotonic() + 110
    while time.monotonic() < deadline:
        try:
            apps, sessions, pending = status()
        except subprocess.SubprocessError:
            previous = None
        else:
            if apps != previous:
                previous, since = apps, time.monotonic()
            if len(apps) == 2 or (not pending and time.monotonic() - since >= 40):
                return apps, sessions, pending
        time.sleep(2)
    return status()


# libqmi lacks NAS Set/Get Dual Standby Preference. QRTR carries QMI without QMUX.
def nas(port, message, payload=b""):
    header = struct.Struct("<BHHH")
    with socket.socket(socket.AF_QIPCRTR, socket.SOCK_DGRAM) as client:
        client.settimeout(4)
        client.sendto(header.pack(0, 1, message, len(payload)) + payload, (0, port))
        reply, sender = client.recvfrom(1024)
    body = reply[header.size :]
    if sender != (0, port) or reply[: header.size] != header.pack(2, 1, message, len(body)):
        raise RuntimeError("Unexpected NAS response")
    fields = {}
    while body:
        if len(body) < 3:
            raise RuntimeError("Truncated NAS field header")
        tag, size = struct.unpack_from("<BH", body)
        fields[tag], body = body[3 : 3 + size], body[3 + size :]
        if len(fields[tag]) != size:
            raise RuntimeError("Truncated NAS field")
    if fields.get(2) != bytes(4):
        raise RuntimeError(f"NAS {message:#x} failed: {fields.get(2)!r}")
    return fields


def primary_only():
    rows = subprocess.check_output(["qrtr-lookup"], text=True, timeout=5)
    # NAS service 3 on node 0.
    for row in rows.splitlines():
        match row.split():
            case ["3", _, _, "0", port, *_] if port.isdecimal():
                port = int(port)
                break
    else:
        raise RuntimeError("No NAS service on QRTR node 0")
    mask = struct.pack("<Q", 1)
    if nas(port, 0x5C).get(0x15) == mask:
        return
    # Automatic standby with tune-away, primary subscription only.
    nas(port, 0x4B, bytes.fromhex("10 0100 05 14 0800") + mask)
    for _ in range(5):
        time.sleep(1)
        if nas(port, 0x5C).get(0x15) == mask:
            return
    raise RuntimeError("NAS did not confirm the requested subscriptions")


def change(role, app=None):
    action = f"activate=yes,slot={app.slot},aid={app.aid}" if app else "activate=no"
    qmi(f"--uim-change-provisioning-session=session-type={role}-gw-provisioning,{action}")


def activate(target):
    for attempt in range(10):
        try:
            apps, sessions, _ = status()
            if apps.get(target.slot) != target:
                raise RuntimeError(f"SIM changed in slot {target.slot}")
            if sessions == {"primary": target.session}:
                print(f"Primary GW confirmed on logical slot {target.slot}")
                return
            if attempt in (0, 3, 6):
                if "secondary" in sessions:
                    change("secondary")
                if sessions.get("primary") != target.session:
                    if "primary" in sessions:
                        change("primary")
                    change("primary", target)
        except subprocess.SubprocessError:
            pass
        time.sleep(1)
    raise RuntimeError(f"Could not confirm primary GW on slot {target.slot}")


def provision(slot=None):
    apps, sessions, _ = discover() if slot is None else status()
    current = next((app for app in apps.values() if app.session == sessions.get("primary")), None)
    if slot is None:
        if not apps:
            print("No USIM detected")
            return
        try:
            primary_only()
        except (OSError, RuntimeError, subprocess.SubprocessError) as error:
            print(f"Standby configuration unavailable: {error}")
        saved = PREFERENCE.read_text().strip() if PREFERENCE.exists() else ""
        preferred = int(saved) if saved in ("1", "2") else None
        target = apps.get(preferred) or current or apps[min(apps)]
    elif slot in apps:
        target = apps[slot]
    else:
        raise RuntimeError(f"No USIM in slot {slot}")

    try:
        activate(target)
    except RuntimeError:
        if current and current != target:
            print(f"Restoring primary GW on slot {current.slot}")
            activate(current)
        raise
    if slot is not None:
        try:
            PREFERENCE.write_text(f"{slot}\n")
        except OSError as error:
            print(f"Could not save primary SIM preference: {error}")
    return target.slot


if __name__ == "__main__":
    try:
        provision(int(sys.argv[1]) if len(sys.argv) > 1 else None)
    except (RuntimeError, subprocess.SubprocessError) as error:
        # ModemManager's systemd unit discards stderr.
        print(f"SIM provisioning failed: {error}")
        sys.exit(1)
