#ifndef SPEEDREPORT_H
#define SPEEDREPORT_H

// The emulation speed messages the server programs print: a line whenever the IO_SPEED
// soft switch changes, and the speed report when they exit. (The throttling itself is
// io_throttle() in memio_driver.c.)

// the name the messages start with ("65816", "z80", "m68k")
void speed_report_name(const char *a_name);

// call with the CPU's cycle count next to io_throttle(): notices IO_SPEED changing,
// prints "<name>: IO_SPEED is now ...", and remembers when and at what cycle count
void speed_report_track(long a_cycles);

// at the end of a run: "estimated emulation speed" is the speed since IO_SPEED was last
// set (or the whole run's, if it never was), then the average over the whole run
// (a_whole_mhz), which counts the time spent at every speed
void speed_report(long a_cycles, double a_whole_mhz);

#endif // SPEEDREPORT_H
