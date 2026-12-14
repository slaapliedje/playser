// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

// VITURE XR glasses (One, Pro): switching between 2D (1920x1080) and 3D
// (side-by-side, 3840x1080) from the app, as their Mode button does.
//
// Their control interface (USB interface 1, a 64-byte HID report) takes
// commands in VITURE's "MCU" frame:
//   0  FF FE              header (replies: FF FD)
//   2  CRC-16, big-endian CCITT-FALSE (0x1021, init 0xFFFF) over bytes 4..end
//   4  length, LE         bytes after this field up to the end marker
//   6  8 bytes of zeros   timestamp, reserved
//   14 command, LE        0x07 read the display mode, 0x08 set it
//   16 counter, LE
//   18 data               mode: '1' 1920x1080, '2' 3840x1080
//   .. 03                 end marker
// The reply to 0x07 and 0x08 carries a status byte (0: done) and the mode.
// Checked on a VITURE Pro (35ca:101d) on 2026-12-13; the frame is from the
// community's notes (go-macos/iokit, bfvogel/viture-webxr-extension,
// obs-nyan-real-3dof). Newer glasses (the Beast, 0x12xx) speak another
// protocol and are left alone.
namespace VitureGlasses {

// Asks connected glasses to switch to 3D (on) or 2D. False if there are
// none it could send to. The display changes about two seconds later
// (main.cpp's display check follows it).
bool setSideBySide(bool on);

// Back to 2D if a Playser that was killed or crashed left them in 3D: at
// start.
void restoreAfterCrash();

}
