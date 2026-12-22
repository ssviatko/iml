Status: the TEMPO LOCK is built (docs/audio.md, "Tempo lock", and its demo in audio/).
The TRACKER is built: audio/tracker68.s and audio/tracker816.a (docs/tracker.md). MIDI is
not planned.

TEMPO LOCK

A new bank of softswitches will be established to enable control of musical tempo.

IO_TEMPO_ENABLE - Write $80 here Enables tempo interrupts and starts the tempo clock. Writing $00 here disables interrupts/clock.
IO_TEMPO_RESET - Write any value here to reset measure & beat pointers and restart from beginning
IO_TEMPO_STARTSTOP - Write a $80 here to run, $00 here to stop. Does not reset MEASURE or PULSE.

Progress indication:

IO_TEMPO_MEASURE - Measure number from 0-65535, reset when tempo is enabled or reset
IO_TEMPO_QUARTER - Beat number within a measure (typically 0-3 for 4/4 time)
IO_TEMPO_PULSE - Pulse number from 0-23
IO_TEMPO_PULSE_STROBE - An $80 here means a tempo interrupt happened. Write $00 here to clear this strobe

Settings:

IO_TEMPO_BPM - This register holds a value between 32 and 287. Write a value between $00 and $FF to set tempo in this range.
IO_TEMPO_PPQ - Write either a $0C or a $18 here to set 12 or 24 pulses per quarter note
IO_TEMPO_SWING - Write a value here betwwen 50 and 75 (decimal) to set the 16th note swing amount
IO_TEMPO_QPM - Quarter notes per measure (typically 4, write any value here from 1-32)

Program flow will typically involve setting the settings items (PPQ, SWING, QPM, TEMPO) and then starting everything
with a write to ENABLE.

Then an interrupt will happen every time PULSE changes. Check if a pulse interrupt happened by checking PULSE_STROBE.
If it's set, then clear the strobe and play the next sound(s) in the sequence that correspond to that pulse position.

PPQ is settable to either 12 or 24. Set to 12 if you only need 16th notes (they occur on the 0, 3, 6, and 9 pulses). 8th notes happen on the 0 and 6 pulse. Triplets happen on the 0, 4, and 8 pulses. 16th note triplets happen on 0, 2, 4, 6, 8, and 10 pulses. Set PPQ to 24 if you need 32nd notes and 32nd note triplets.

A demo program will be written to demonstrate playback of sounds to a tempo lock. It will play a simple song that contains a beat (kick, snare, hi hat, and toms) on sounds 0-3, a melody on sound 4, and bass line on sound 5. The user will have the ability to start/stop the sequence, reposition to a specific MEASURE/BEAT, and set the tempo from 32-287.

Demo sounds used by the demo program will be placed in their own directory as SND files, so they can be loaded by the TRACKER program (see below)

MIDI

(tbd)

Eventually the output of the tracker program will be routable to a MIDI out to be played by an external instrument (tracks 0-15, MIDI channel 1, tracks 16-31, MIDI channel 2). MIDI channels will be settable.

Also, The tracker will respond to MIDI IN and will play it's tracks in memory at the MIDI note numbers of the MIDI in data.

This will be implemented later and further descriptions will be written about it's functionality.

TRACKER

A tracker program will be written for IML. It will use the mode 6 screen and it will allow the user to keep a pallette of 256 sounds. Program will allow loading these sounds from files (or loading up entire directories). In the main part of the screen, a list of 8 tracks "tracker style" where each track can be assigned a sound from the pallette of 256. 32 tracks total will be available by scrolling left and right. The "roll" can be set to 1, 2, 3, 4, 6, 12, or 24 events per quarter note. Tempo and quarters/measure will be a global setting, as will the length of the roll in measures.

Sounds: Each sound in the pallette will be assigned a root MIDI note number that the sample plays at when played back at it's default frequency.

MIDI note numbers: Standard 0-127 MIDI note numbers, represented by their keyboard/octave position (e.g. C4, E5, A#3, etc)

Events: Each event will have the MIDI note number, volume, panorama position, and filter amount. An event will start with a TRIGGER and end with a release. Eevents may span multiple slots in the roll. Events trigger at the start of a roll point and may release at any point between event slots. A good visual representation of this is a quadrilateral polygon covering the trigger/release phase of the event's space (different color for every track).

Program will allow user to manipulate individual events, select and copy/paste them within a track or between tracks, delete/cut, undo, etc.

Start/stop/rewind/fast forward/pause buttons will be made available to manage the playing of the roll. File commands to load/save songs, etc.

