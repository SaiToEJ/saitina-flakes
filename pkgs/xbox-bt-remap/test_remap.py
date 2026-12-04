#!/usr/bin/env python3
"""Unit tests for the Xbox Bluetooth button and axis translation."""

import unittest

from evdev import ecodes

import xbox_bt_remap as remap


# Codes measured on the raw device, in the order the buttons appear on the pad.
PHYSICAL = {
    "A": 0x130,
    "B": 0x131,
    "X": 0x132,
    "Y": 0x133,
    "LB": 0x134,
    "RB": 0x135,
    "View": 0x136,
    "Menu": 0x137,
    "LS": 0x138,
    "RS": 0x139,
}

# What the virtual device must expose, in ascending code order: the indices the
# SDL mapping of the consumers assigns to each button.
EXPECTED_FRAME = [*range(0x130, 0x13F), ecodes.BTN_TRIGGER_HAPPY1]

HID_GENERIC_AXES = [
    ecodes.ABS_X,
    ecodes.ABS_Y,
    ecodes.ABS_Z,
    ecodes.ABS_RZ,
    ecodes.ABS_GAS,
    ecodes.ABS_BRAKE,
]


class ButtonLayoutTest(unittest.TestCase):
    def test_every_physical_button_lands_on_its_index(self):
        # (physical button, expected index in the virtual device)
        expected = {
            "A": 0,
            "B": 1,
            "X": 3,
            "Y": 4,
            "LB": 6,
            "RB": 7,
            "Menu": 11,
            "LS": 13,
            "RS": 14,
            "View": 15,
        }
        frame = remap.virtual_key_codes(PHYSICAL.values())
        self.assertEqual(frame, EXPECTED_FRAME)
        for name, index in expected.items():
            self.assertEqual(frame.index(remap.target_for(PHYSICAL[name])), index, name)

    def test_buttons_the_pad_lacks_hold_their_index(self):
        frame = remap.virtual_key_codes(PHYSICAL.values())
        emitted = [remap.target_for(c) for c in PHYSICAL.values()]
        for index in (2, 5, 8, 9, 10, 12):
            self.assertNotIn(frame[index], emitted)

    def test_keys_that_are_not_buttons_are_dropped(self):
        self.assertIsNone(remap.target_for(0x9E))


class AxisMapTest(unittest.TestCase):
    def test_axes_land_on_the_indexes_of_the_profile(self):
        self.assertEqual(remap.axis_target(ecodes.ABS_GAS), ecodes.ABS_Z)  # right X -> 2
        self.assertEqual(remap.axis_target(ecodes.ABS_BRAKE), ecodes.ABS_RX)  # right Y -> 3
        self.assertEqual(remap.axis_target(ecodes.ABS_Z), ecodes.ABS_RY)  # LT -> 4
        self.assertEqual(remap.axis_target(ecodes.ABS_RZ), ecodes.ABS_RZ)  # RT -> 5

    def test_left_stick_is_untouched(self):
        for code in (ecodes.ABS_X, ecodes.ABS_Y):
            self.assertEqual(remap.axis_target(code), code)

    def test_virtual_axes_are_published_in_index_order(self):
        self.assertEqual(
            remap.virtual_axis_codes(HID_GENERIC_AXES),
            [ecodes.ABS_X, ecodes.ABS_Y, ecodes.ABS_Z, ecodes.ABS_RX, ecodes.ABS_RY, ecodes.ABS_RZ],
        )


if __name__ == "__main__":
    unittest.main()
