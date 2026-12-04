#!/usr/bin/env python3
"""Deliver the xpad button scheme for the Xbox Wireless Controller over Bluetooth.

On this host the controller (045E:02FD over Bluetooth) is claimed by `hid-generic`:
the signed CachyOS kernel ships no module build tree, so xpadneo cannot be built at
all, and `module.sig_enforce=1` (an EAC v2 requirement) would reject an unsigned
module anyway. `hid-generic` numbers the buttons sequentially in report-descriptor
order, so the physical buttons land on codes whose Linux names mean another
position: X arrives as BTN_C (0x132), Y as BTN_NORTH (0x133), LB as BTN_WEST
(0x134), RB as BTN_Z (0x135), View as BTN_TL (0x136), Menu as BTN_TR (0x137),
LS as BTN_TL2 (0x138) and RS as BTN_TR2 (0x139).

SDL resolves gamepads by code name (BTN_X = 0x133 for X, BTN_Y = 0x134 for Y,
BTN_TL = 0x136 for the left shoulder, BTN_SELECT = 0x13a for Back, BTN_START for
Start), so with that node every button after B is wrong: pressing Y reports X,
pressing LB reports Y, LB/RB act as View/Menu and Start, the stick clicks and the
guide button never arrive.

This service takes the physical node exclusively (EVIOCGRAB) and re-exposes it as a
uinput device that publishes exactly the codes xpad and xpadneo publish, which is
the contract the previous `hardware.xpadneo` commits established. Axes and D-pad
hat are forwarded untouched. The hid-generic node advertises no force feedback
capability, so the virtual device declares none either.
"""

from __future__ import annotations

import argparse
import logging
import sys
import threading
import time

from evdev import AbsInfo, InputDevice, UInput, ecodes, list_devices

SOURCE_NAME = "Xbox Wireless Controller"
SOURCE_VENDOR = 0x045E
SOURCE_PRODUCT = 0x02FD
SOURCE_BUSTYPE = ecodes.BUS_BLUETOOTH
VIRTUAL_NAME = "Xbox Wireless Controller (xpad)"

# Source code (what the generic driver emits) -> target code (what xpad emits).
BUTTON_MAP = {
    0x130: ecodes.BTN_SOUTH,  # A, already correct
    0x131: ecodes.BTN_EAST,  # B, already correct
    0x132: ecodes.BTN_X,  # X, arrives as BTN_C
    0x133: ecodes.BTN_Y,  # Y, arrives as BTN_NORTH
    0x134: ecodes.BTN_TL,  # LB, arrives as BTN_WEST
    0x135: ecodes.BTN_TR,  # RB, arrives as BTN_Z
    0x136: ecodes.BTN_SELECT,  # View, arrives as BTN_TL
    0x137: ecodes.BTN_START,  # Menu, arrives as BTN_TR
    0x138: ecodes.BTN_THUMBL,  # LS click, arrives as BTN_TL2
    0x139: ecodes.BTN_THUMBR,  # RS click, arrives as BTN_TR2
    0x13A: ecodes.BTN_MODE,  # Share, arrives as BTN_SELECT
    # Descriptor buttons with no standard Xbox equivalent: keep them instead of
    # dropping them, but under codes that carry no positional meaning.
    0x13B: ecodes.BTN_TRIGGER_HAPPY1,
    0x13C: ecodes.BTN_TRIGGER_HAPPY2,
    0x13D: ecodes.BTN_TRIGGER_HAPPY3,
    0x13E: ecodes.BTN_TRIGGER_HAPPY4,
}

# Source axis -> target axis. `hid-generic` publishes the right stick as
# ABS_GAS/ABS_BRAKE and never advertises ABS_RX/ABS_RY, so SDL ends up using
# the trigger axes for the right stick (Eden showed "Right Stick: Axis 2/3").
AXIS_MAP = {
    ecodes.ABS_GAS: ecodes.ABS_RX,
    ecodes.ABS_BRAKE: ecodes.ABS_RY,
}

# Hats are not axes for SDL, but they must still be published by the device.
HAT_CODES = range(ecodes.ABS_HAT0X, ecodes.ABS_HAT3Y + 1)

# The virtual device must never advertise these: their names describe a
# different physical position and consumers trust the name over the index.
FORBIDDEN_TARGETS = frozenset(
    {
        ecodes.BTN_C,  # 0x132
        ecodes.BTN_Z,  # 0x135
        ecodes.BTN_TL2,  # 0x138
        ecodes.BTN_TR2,  # 0x139
    }
)


def target_for(code: int) -> int | None:
    """Return the code the virtual device must emit, or None to drop it.

    Keys that are not gamepad buttons (`hid-generic` also exposes KEY_BACK on
    this node) must not reach the virtual device: a lower code sorts first and
    shifts every SDL button index by one, which is what made the left shoulder
    resolve to the right one.
    """
    return BUTTON_MAP.get(code)


def axis_target(code: int) -> int:
    """Return the axis the virtual device must emit for a source axis code."""
    return AXIS_MAP.get(code, code)


def virtual_axis_codes(source_codes) -> list[int]:
    """Return the non-hat axes the virtual device must advertise."""
    return sorted({axis_target(code) for code in source_codes if code not in HAT_CODES})


def virtual_key_codes(source_codes) -> list[int]:
    """Return the key codes the virtual device must advertise."""
    codes = {BUTTON_MAP[code] for code in source_codes if code in BUTTON_MAP}
    forbidden = codes & FORBIDDEN_TARGETS
    if forbidden:
        raise ValueError(f"virtual device would advertise {sorted(forbidden)}")
    return sorted(codes)


def find_source(name: str = SOURCE_NAME) -> InputDevice | None:
    """Return the open gamepad node of the controller, or None."""
    for path in sorted(list_devices()):
        try:
            device = InputDevice(path)
        except OSError:
            continue
        info = device.info
        keys = device.capabilities().get(ecodes.EV_KEY, [])
        if (
            device.name == name
            and info.bustype == SOURCE_BUSTYPE
            and info.vendor == SOURCE_VENDOR
            and info.product == SOURCE_PRODUCT
            and ecodes.BTN_SOUTH in keys
        ):
            return device
        device.close()
    return None


def build_virtual(device: InputDevice) -> UInput:
    """Create the uinput device that publishes the xpad codes."""
    caps = device.capabilities(absinfo=True)
    events = {ecodes.EV_KEY: virtual_key_codes(caps[ecodes.EV_KEY])}
    if ecodes.EV_ABS in caps:
        events[ecodes.EV_ABS] = [
            (axis_target(code), info) for code, info in caps[ecodes.EV_ABS]
        ]
    return UInput(
        events,
        name=VIRTUAL_NAME,
        vendor=SOURCE_VENDOR,
        product=SOURCE_PRODUCT,
        version=device.info.version,
        bustype=SOURCE_BUSTYPE,
    )


def forward(device: InputDevice, virtual: UInput) -> None:
    """Translate every event from the physical node into the virtual one."""
    for event in device.read_loop():
        if event.type == ecodes.EV_SYN:
            virtual.syn()
        elif event.type == ecodes.EV_KEY:
            target = target_for(event.code)
            if target is not None:
                virtual.write(ecodes.EV_KEY, target, event.value)
        elif event.type == ecodes.EV_ABS:
            virtual.write(ecodes.EV_ABS, axis_target(event.code), event.value)


def serve(device: InputDevice) -> None:
    """Grab the controller and re-emit it until it disconnects."""
    logging.info("remapping %s at %s", device.name, device.path)
    device.grab()
    try:
        virtual = build_virtual(device)
    except Exception:
        device.ungrab()
        device.close()
        raise
    logging.info("virtual node ready at %s", virtual.device.path)
    try:
        forward(device, virtual)
    finally:
        virtual.close()
        device.ungrab()
        device.close()


def _forward_quietly(device: InputDevice, virtual: UInput) -> None:
    """Forward events, ignoring the disconnect that ends the loop."""
    try:
        forward(device, virtual)
    except OSError:
        pass


def self_test() -> int:
    """Create a fake controller and verify the translation end to end."""
    source = UInput(
        {
            ecodes.EV_KEY: sorted(BUTTON_MAP),
            ecodes.EV_ABS: [(ecodes.ABS_X, AbsInfo(0, -32768, 32767, 0, 0, 0))],
        },
        name="xbox-bt-remap-self-test",
        vendor=SOURCE_VENDOR,
        product=SOURCE_PRODUCT,
        version=0x0903,
        bustype=SOURCE_BUSTYPE,
    )
    time.sleep(0.3)
    device = find_source(name="xbox-bt-remap-self-test")
    if device is None:
        print("FAIL: the fake controller was not detected", file=sys.stderr)
        return 1
    device.grab()
    virtual = build_virtual(device)
    threading.Thread(
        target=_forward_quietly, args=(device, virtual), daemon=True
    ).start()
    time.sleep(0.3)
    try:
        for code in sorted(BUTTON_MAP):
            source.write(ecodes.EV_KEY, code, 1)
            source.write(ecodes.EV_KEY, code, 0)
            source.syn()
        time.sleep(0.4)
        seen = []
        for _ in range(20):
            try:
                batch = list(virtual.device.read())
            except BlockingIOError:
                break
            seen += [
                event.code
                for event in batch
                if event.type == ecodes.EV_KEY and event.value == 1
            ]
            time.sleep(0.02)
    finally:
        virtual.close()
        device.ungrab()
        device.close()
        source.close()
    expected = [BUTTON_MAP[code] for code in sorted(BUTTON_MAP)]
    if seen != expected:
        print(f"FAIL: expected {expected}, got {seen}", file=sys.stderr)
        return 1
    print(f"OK: {len(expected)} buttons translated to the xpad scheme")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="check the translation against a fake uinput controller and exit",
    )
    parser.add_argument("-v", "--verbose", action="store_true")
    args = parser.parse_args(argv)
    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="xbox-bt-remap: %(message)s",
    )
    if args.self_test:
        return self_test()
    while True:
        device = find_source()
        if device is None:
            time.sleep(1)
            continue
        try:
            serve(device)
        except OSError as error:
            logging.warning("lost the controller: %s", error)
            time.sleep(1)


if __name__ == "__main__":
    sys.exit(main())
