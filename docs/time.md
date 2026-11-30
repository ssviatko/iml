Proposal for timekeeping in memio_driver

New softswitches: (all little-endian)

1bfca0-1Bfca7: IO_CLOCK_EPOCH: 64 bit epoch seconds
1bfca8-1bfca9: IO_CLOCK_MS: Milliseconds within current second
1bfcaa: IO_CLOCK_HOUR: Current hour (24 hour clock)
1bfcab: IO_CLOCK_MINUTE: Current minute (0-59)
1bfcac: IO_CLOCK_SECOND: Current second (0-59)
1bfcad: IO_CLOCK_MONTH: Current month (0-11)
1bfcae: IO_CLOCK_DOM: Current day of month (1-31)
1bfcaf-1bfcb0: IO_CLOCK_YEAR: Current year (0-65535)
1bfcb1: IO_CLOCK_DOW: Current day of week (0-6, Sunday = 0)
1bfcb2: IO_CLOCK_UPDATE: Writing here updates clock data

(The year needs two bytes for 0-65535, so it takes 1bfcaf-1bfcb0, and DOW and UPDATE move up one to 1bfcb1 and 1bfcb2.)

The time is local time; IO_CLOCK_EPOCH is seconds since 1970-01-01 00:00 UTC.

A program will want to write to 1bfcb2 (any value) and then read from the other locations to retrieve the data.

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


