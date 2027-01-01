# qconsole: the IML console in Qt 6

qconsole is a console like `fconsole`, built with Qt 6 Widgets. It does what fconsole
does:
- shows the screen in every video mode, with the sprites and the tile layer
- plays the sound through ALSA
- sends the keyboard and the mouse to the machine
- hides the system's mouse pointer while the program draws its own

Unlike fconsole, it opens with an empty screen. Connect to a server from the
**Machine** menu.

It uses the same `memio_driver.c`, `sound.c` and character ROM as fconsole, from the
directory above.

## What to install

You need Qt 6.5 or later (Widgets), CMake 3.19 or later, a C/C++ compiler, and the ALSA
headers if you want sound.

### Debian (13 "trixie") and Ubuntu

```sh
sudo apt-get install build-essential cmake qt6-base-dev libasound2-dev
```

- `qt6-base-dev` provides the Qt 6 Core, Gui and Widgets headers and CMake files. It
  also brings the OpenGL and Vulkan headers they refer to, and qmake6.
- `libasound2-dev` is the ALSA headers, for sound. Without them qconsole still builds,
  but the sounds play in silence.

Running qconsole only needs the Qt libraries (`libqt6widgets6`, which the desktop has
already) and the platform plugins (`qt6-qpa-plugins`, which includes X11 and Wayland).

### Arch Linux

```sh
sudo pacman -S --needed base-devel cmake qt6-base alsa-lib
```

On Arch, `qt6-base` includes the headers and CMake files, and `alsa-lib` includes the
ALSA headers.

## Building

`make` in the iml directory builds it with everything else, from scratch each time (it
removes `qtconsole/build` first, so a change to `memio_driver.c` or a header is never
missed). The iml directory has a link to it, `qconsole` (in git, so a fresh clone has it;
it works once `make` has run). To build it by hand, from this directory:

```sh
cmake -B build
cmake --build build -j
```

The program is `build/qconsole`. The C files are always built with `-O3`, as the Makefile
builds them, even in a Debug build: `memio_driver.c` only compiles when gcc optimizes.

## Running

```sh
./qtconsole/build/qconsole                 # an empty console: Machine > Connect to server...
./qconsole                                 # the same, through the link in the iml directory
./qtconsole/build/qconsole -e ./m68k       # start the 68000 machine and show it, as fconsole -e
./qtconsole/build/qconsole -a ./m68k       # connect to a server started by hand
./qtconsole/build/qconsole -n -e ./65816   # no sound device, for this run only
```

The server's directory is the machine's directory. It must have the `token` file (the
shared memory and the message queues are found through it), the ROMs, and the volumes
(`vol0` ...).

**Machine > Connect to server...** offers the servers it finds (m68k, 65816, z80 ...), the
last ones used, and a Browse button. A check box connects to a server already running
instead of starting one.

A server that qconsole starts writes its messages to the terminal qconsole was started
from. It stops when you choose Disconnect or close the window, as it does with fconsole.
Ctrl-C in that terminal (or SIGTERM, SIGHUP) closes the window the same way, so the server
stops and its shared memory and queues go with it.

Before it starts a server, qconsole takes away any shared memory and queues an earlier run
left behind (a crash, `kill -9`): a stale message in a queue (the old server's goodbye)
would otherwise end the new connection at once. It says so in the terminal. Connecting to
a server already running (`-a`) leaves them alone, since they're that server's.

### The menus

- **Machine**: Connect, Disconnect, Warm reset (Ctrl-Alt-End), Power off (Ctrl-Alt-Q),
  Speed, Quit.
  - **Speed** holds the CPU to 1, 2, 4 ... 255 MHz, or lets it run at full speed. Other...
    takes any number from 0 to 255. This is IO_SPEED, which a program can also set: the
    menu shows the speed in effect each time it opens. A machine starts at its CPU's default:
    16 MHz for the 68000 and the 65816, 8 MHz for the Z80 (every console sets it when it
    connects; the server names its CPU in SERVERALIVE's byte). The menus have no keyboard shortcuts, because the Ctrl and Alt keys belong to
  the machine.
- **Edit > Preferences...**: the settings, a page each:
  - **Sound**: the output device, picked from ALSA's list: default, none, pipewire,
    pulse, the cards. You can also type a name that isn't listed. A new device takes
    over at once.
  - **Serial**: the tty on each of the four serial ports (docs/serial.md): none, a device
    found in /dev/serial/by-id, /dev/ttyUSB*, /dev/ttyACM* or /dev/ttyS*, or a path you
    type. "Look again" rescans. A change takes over at once.
  - **Display**: the scale, smooth scaling, and the status bar.
- **View**: Full screen (F11), and Scale (the same choice as in Preferences).

### Scale

- **Fit to window** (the default) scales the picture to the window at any size,
  whole-number scales or not. Where the window's shape differs from the screen's
  (960 x 544: mode 3's pixels, or mode 10's 160 x 68 characters of 6 x 8 pixels; the
  other modes are drawn into it 2, 4 or 8 times as big), black bars fill the sides or the top and bottom.
- **1x ... 4x** draws each pixel of that picture as that many screen pixels, and sizes the
  window to fit. Maximized or full screen, the picture stays at that scale in the
  middle. A window too small for the scale gets the largest whole number that fits.
- **Smooth scaling** filters the picture. When it is off (the default), pixels stay
  sharp, though at scales that aren't whole numbers some are a screen pixel wider than
  others.

The settings are kept in `~/.config/IML/qconsole.conf` (a scale saved by an older
version, which counted in 480 x 272 pictures, is halved, rounded up). The `-d` and `-n` options choose
the sound device for one run without changing the saved setting, and `-S DEVICE` (up to
four times: port 0 first) does the same for the serial ports:

    ./qtconsole/build/qconsole -e ./m68k -S /dev/ttyUSB0

## Adding a setting

1. Add a member in `Prefs`, and its load and save, in `preferencesdialog.h/.cpp`.
2. Add a control on a page of `PreferencesDialog` (or a new tab).
3. Put it into effect in `ConsoleWindow::applyPrefs()`.

## The files

| file | what it is |
|---|---|
| `main.cpp` | the command line |
| `consolewindow.*` | the window, the menus, connecting, the frame timer (~120 a second) |
| `screenwidget.*` | the screen: scaling, bars, the keyboard and the mouse |
| `preferencesdialog.*` | the settings and the Preferences window |
| `iml_link.*` | C: the drawing (fastconsole.c's) and the calls into memio_driver.c and sound.c |
