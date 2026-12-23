(Status: built as described below, in memio_driver.c (the switches are in
memio_driver.h). TIMEGET, TIME$ and the TIME... variables are in both BASICs (68000 and
65816; BASIC_README, "Time"). The Z80 sees the switches at $E0A0-$E0B2. IO_CLOCK_SECOND
can be 60 in a leap second. The MLIs date the files they create and change from these
switches, as ProDOS date and time words: docs/mli.md.)

Proposal for timekeeping in memio_driver

New softswitches: (all little-endian)

dffca0-dffca7: IO_CLOCK_EPOCH: 64 bit epoch seconds
dffca8-dffca9: IO_CLOCK_MS: Milliseconds within current second
dffcaa: IO_CLOCK_HOUR: Current hour (24 hour clock)
dffcab: IO_CLOCK_MINUTE: Current minute (0-59)
dffcac: IO_CLOCK_SECOND: Current second (0-59)
dffcad: IO_CLOCK_MONTH: Current month (0-11)
dffcae: IO_CLOCK_DOM: Current day of month (1-31)
dffcaf-dffcb0: IO_CLOCK_YEAR: Current year (0-65535)
dffcb1: IO_CLOCK_DOW: Current day of week (0-6, Sunday = 0)
dffcb2: IO_CLOCK_UPDATE: Writing here updates clock data

(The year needs two bytes for 0-65535, so it takes dffcaf-dffcb0, and DOW and UPDATE move up one to dffcb1 and dffcb2.)

The time is local time; IO_CLOCK_EPOCH is seconds since 1970-01-01 00:00 UTC.

A program will want to write to dffcb2 (any value) and then read from the other locations to retrieve the data.

68k BASIC:

A TIME$ built in variable will be added that will contain the time in ISO8601 format with milliseconds.

The following built-in variables will contain parts of the time data:

TIMEYEAR
TIMEMONTH
TIMEDOM
TIMEDOW
TIMEHOUR
TIMEMINUTE
TIMESECOND
TIMEMS
TIMEEPOCH

In addition, so the various components of the time are synchronized, a trigger keyword will be added:

TIMEGET

This will write to IO_CLOCK_UPDATE to refresh the time data.


