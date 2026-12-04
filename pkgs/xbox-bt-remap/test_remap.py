#!/usr/bin/env python3
"""Unit tests for the Xbox Bluetooth button translation table."""

import unittest
from unittest import mock

from evdev import ecodes

import xbox_bt_remap as remap


# What hid-generic actually exposes for 045E:02FD: 15 sequential buttons plus a
# key code for the share/guide path.
HID_GENERIC_KEYS = list(range(0x130, 0x13F)) + [0x9E]


class ButtonMapTest(unittest.TestCase):
    def test_physical_buttons_use_the_xpad_scheme(self):
        expected = {
            0x130: ecodes.BTN_SOUTH,  # A
            0x131: ecodes.BTN_EAST,  # B
            0x132: ecodes.BTN_X,  # X
            0x133: ecodes.BTN_Y,  # Y
            0x134: ecodes.BTN_TL,  # LB
            0x135: ecodes.BTN_TR,  # RB
            0x136: ecodes.BTN_SELECT,  # View
            0x137: ecodes.BTN_START,  # Menu
            0x138: ecodes.BTN_THUMBL,  # LS click
            0x139: ecodes.BTN_THUMBR,  # RS click
            0x13A: ecodes.BTN_MODE,  # Share / guide
        }
        for source, target in expected.items():
            self.assertEqual(remap.target_for(source), target, hex(source))

    def test_every_source_maps_to_a_distinct_target(self):
        targets = [remap.target_for(code) for code in range(0x130, 0x13F)]
        self.assertEqual(len(targets), len(set(targets)))

    def test_no_target_keeps_a_misleading_name(self):
        targets = {remap.target_for(code) for code in range(0x130, 0x13F)}
        self.assertEqual(targets & remap.FORBIDDEN_TARGETS, set())

    def test_keys_that_are_not_buttons_are_dropped(self):
        # hid-generic also exposes KEY_BACK (0x9e) on this node. Forwarding it
        # made it the lowest code, so it took index 0 and shifted every SDL
        # button by one (left shoulder resolved as the right one).
        self.assertIsNone(remap.target_for(0x9E))
        self.assertIsNone(remap.target_for(0x2C0))


class AxisMapTest(unittest.TestCase):
    def test_right_stick_returns_to_the_xpad_axes(self):
        # hid-generic exposes the right stick as ABS_GAS/ABS_BRAKE instead of
        # ABS_RX/ABS_RY, so the triggers end up sharing indices with the stick.
        self.assertEqual(remap.axis_target(ecodes.ABS_GAS), ecodes.ABS_RX)
        self.assertEqual(remap.axis_target(ecodes.ABS_BRAKE), ecodes.ABS_RY)

    def test_left_stick_and_triggers_are_untouched(self):
        for code in (ecodes.ABS_X, ecodes.ABS_Y, ecodes.ABS_Z, ecodes.ABS_RZ):
            self.assertEqual(remap.axis_target(code), code)

    def test_virtual_axes_sorted_like_xpad(self):
        source = [
            ecodes.ABS_X,
            ecodes.ABS_Y,
            ecodes.ABS_Z,
            ecodes.ABS_RZ,
            ecodes.ABS_GAS,
            ecodes.ABS_BRAKE,
            ecodes.ABS_HAT0X,
            ecodes.ABS_HAT0Y,
        ]
        codes = remap.virtual_axis_codes(source)
        self.assertEqual(
            codes, [ecodes.ABS_X, ecodes.ABS_Y, ecodes.ABS_Z, ecodes.ABS_RX, ecodes.ABS_RY, ecodes.ABS_RZ]
        )


class VirtualCapabilitiesTest(unittest.TestCase):
    def test_virtual_device_advertises_the_xpad_set(self):
        codes = remap.virtual_key_codes(HID_GENERIC_KEYS)
        self.assertEqual(
            codes,
            sorted(
                {
                    ecodes.BTN_SOUTH,
                    ecodes.BTN_EAST,
                    ecodes.BTN_X,
                    ecodes.BTN_Y,
                    ecodes.BTN_TL,
                    ecodes.BTN_TR,
                    ecodes.BTN_SELECT,
                    ecodes.BTN_START,
                    ecodes.BTN_THUMBL,
                    ecodes.BTN_THUMBR,
                    ecodes.BTN_MODE,
                    ecodes.BTN_TRIGGER_HAPPY1,
                    ecodes.BTN_TRIGGER_HAPPY2,
                    ecodes.BTN_TRIGGER_HAPPY3,
                    ecodes.BTN_TRIGGER_HAPPY4,
                }
            ),
        )

    def test_virtual_button_indices_start_with_the_xpad_order(self):
        codes = remap.virtual_key_codes(HID_GENERIC_KEYS)
        self.assertGreaterEqual(codes[0], 0x130)
        self.assertEqual(
            codes[:11],
            [
                ecodes.BTN_SOUTH,  # 0 A
                ecodes.BTN_EAST,  # 1 B
                ecodes.BTN_X,  # 2 X
                ecodes.BTN_Y,  # 3 Y
                ecodes.BTN_TL,  # 4 LB
                ecodes.BTN_TR,  # 5 RB
                ecodes.BTN_SELECT,  # 6 View
                ecodes.BTN_START,  # 7 Menu
                ecodes.BTN_MODE,  # 8 Guide
                ecodes.BTN_THUMBL,  # 9 LS
                ecodes.BTN_THUMBR,  # 10 RS
            ],
        )

    def test_virtual_device_refuses_misleading_codes(self):
        # El mando real anuncia 0x132/0x135/0x138/0x139 como códigos de origen,
        # así que el rechazo no se puede comprobar con ellos: los cuatro pasan
        # por BUTTON_MAP. Se inyecta un descriptor ajeno que llegaría intacto al
        # nodo virtual con un nombre que describe otra posición física.
        with mock.patch.dict(remap.BUTTON_MAP, {0x2C0: ecodes.BTN_C}):
            with self.assertRaises(ValueError):
                remap.virtual_key_codes([0x2C0])
        with mock.patch.dict(remap.BUTTON_MAP, {0x2C1: ecodes.BTN_TL2}):
            with self.assertRaises(ValueError):
                remap.virtual_key_codes([0x2C1])


if __name__ == "__main__":
    unittest.main()
