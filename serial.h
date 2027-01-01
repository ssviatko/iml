// serial.h - the serial ports (docs/serial.md), the server's side (serial.c)
#ifndef SERIAL_H
#define SERIAL_H

#include <stdint.h>

// after mem_driver_startup: the registers at their defaults, every port closed. The ttys are
// put back as they were when the server exits
void serial_startup(void);
// a message from the console: 0 if it isn't one of serial's
int serial_message(uint16_t a_address, uint8_t a_byte);
// from the CPU loop: moves bytes (touches the ttys at most once a millisecond)
void serial_poll(void);
// instead of nanosleep while the CPU is halted or waiting: sleeps up to A_NS, less if a
// port has something to do
void serial_sleep(long a_ns);
// a warm reset: no interrupts enabled, the queues empty (the ports stay open)
void serial_reset(void);

#endif // SERIAL_H
