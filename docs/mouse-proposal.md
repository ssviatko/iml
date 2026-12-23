Status: implemented (see docs/mouse.md, which is right where the two differ); kept as written.

Mouse support proposal

Mouse softswitches live at $07-$0f.

$08-$09 IO_MOUSE_EVENT_X - X coordinate of location of mouse event (button press, release, mouseover, etc)
$0A-$0B IO_MOUSE_EVENT_Y - Y coordinate of location of mouse event (button press, mouseover, etc)
$0C     IO_MOUSE_BUTTON - X windows button ID number of button that generated event (0 for other kinds of events)
$0D     IO_MOUSE_STROBE - Nonzero if a mouse event happened. Location on screen is in IO_MOUSE_EVENT.
    $01 - Button press happened
    $02 - Button release happened
    $03 - Mouseover event (mouse moved to X, Y)
    Write a value here to dequeue the mouse event and push the next event forward
    (will revert to a 0x00 byte if no mouse events are waiting)
$0E     IO_MOUSEQ_SIZE - Number of mouse events in the event queue.
$0F     IO_MOUSEQ_CLEAR - Write here to clear mouse event queue.
$07     IO_MOUSEQ_INT - $80 if mouse interrupts enabled, $00 if not.
    When mouse interrupts are enabled, an IRQ will be generated any time a mouse event occurs.
    Write a byte here to set interrupts on/off, or read to read the status

Interrupts will be enabled in the 65816 and 68000 emulators to enable mouse interrupt operation.
On both processors, a facility should be written in the ROM where a user (or any machine language program)
can register an interrupt handler callback. Clear carry means the interrupt was handled, set carry means
it was not, or an error occurred. Unclaimed interrupts are a fatal error which should produce an error message
centered on the screen in red and then a jump to an infinite loop, requiring control-alt-end to release.
The fatal error routine should be reusable for other future fatal errors as they are defined.

Mouse support will be implemented in fastconsole.c in the long switch statement that parses
X windows events. Appropriate event masks will be set up to receive these events. Appropriate message queue
messages will be created to tell the server that mouse events have occurred, similar to how key press events
are handled now. Then the server (via memio_driver) will write the appropriate data to the soft switches
above and trigger IRQ's if necessary.

The mouse queue will hold the most recent 1024 mouse events, and when the event queue fills up,
new mouse events will be ignored until the queue is either read or cleared.

In the ROM (on both processors), a sprite table will be kept in ROM of common mouse cursor shapes (arrow, i-beam, cross,
watch, etc). An API will be exposed in ROM (the mouse API) that will enable/disable the mouse, show/hide/change the
cursor, schedule callbacks for mouse events, allow custom mouse cursors, etc..

This ROM mouse API will be used eventually for a remake of the "Lemmings" game, where mouse clicks
are required to select lemmings and direct them on the screen.

A demonstration program will be written using mode 6 that clears the screen, shows a mouse cursor, and
prints the current X/Y location of the mouse and location of last button press (with button ID). Q will
quit the program. This will be compiled separately and loaded with bload, like how the warren program loads.
This demo program will fully exploit interrupt-driven mouse tracking.

A sprite editor program will be written that uses mode 6. It will be mouse driven and show a selectable 8x8 or 16x16
zoomed blocky window where sprite data can be painted. Common paint tools will be provided. A pallette
with colors selectable from 4096 will be provided. The sprite editor will have a facility load and
save single sprites and/or entire sprite tables from a ProDOS volume. The sprite editor will be capable of
loading sprites directly from the ROM mouse cursor sprite table or any other sprite table in memory.


