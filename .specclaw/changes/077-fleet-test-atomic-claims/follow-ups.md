# Follow-ups

- [bug] `plugins/specclaw/bin/specclaw-change-lock:160` and `plugins/specclaw/bin/specclaw-browser-lock:270` take their lock with `mkdir` as an atomic test-and-set. uutils coreutils 0.10.0 `mkdir` (Ubuntu 26.04) is not atomic: two racing calls both succeeded in 24 of 300 pairs. Two agents on such a host can both take the same change lock or browser slot. Needs its own change (for example `flock(2)` or a raw `mkdir(2)` via python3).
