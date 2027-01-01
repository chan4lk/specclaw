# Follow-ups: 080-file-length-gate

- `specclaw-file-length`: an unreadable source file or a missing `lib/non-production-paths.txt` ends in a Python traceback (exit 1) rather than exit 2 "could not check"; catch OSError around the listing and the reads.
- `specclaw-file-length --write-baseline` with the gate off exits 2 after the "off" line; add a line saying the baseline needs the gate on.
- The sibling change 079 (integration-branch mode) may grow a baselined file; whichever of 079/080 merges second re-runs `specclaw-file-length .` and, only where a file legitimately grew in the other change, splits it rather than re-baselining.
- The 28 baselined files (`.specclaw/gate-baseline.json`) are split by the production-first file length work the developer queued (500-line rule, 2027-01-01).
