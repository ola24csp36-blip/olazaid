# LiSP — Reference Implementation and Test Vectors

Companion artifacts for the paper *"A Lightweight 128-bit Block Cipher with
Built-in Tamper Detection for Resource-Constrained IoT Devices: LiSP."*

## Design summary
- 128-bit block, 128-bit key, **8 rounds**.
- Substitution layer: **PRESENT 4-bit S-box** `[C,5,6,B,9,0,A,D,3,E,F,8,4,7,1,2]`,
  followed by a PRESENT-style bit-permutation and key-dependent linear mixing.
- Output container: **140 bits** = 128-bit ciphertext + 8-bit linking seed + 4-bit
  structural integrity tag, interleaved at fixed positions.
- The 8-bit seed is derived from eight fixed plaintext positions in the first block
  and drives inter-block key/position chaining.

## Files
- `software/cipher.py`          — LiSP core: encryption, decryption, 4-bit tamper hash, container build.
- `software/key_schedule.py`    — seed extraction + shared-key round-key derivation.
- `software/generate_vectors.py`— regenerates and self-verifies the test vectors.
- `software/test_vectors.txt`   — reference vectors (test key `2B7E1516 28AED2A6 ABF71588 09CF4F3C`).
- `hardware/cipher_core.sv`     — Verilog core (S-box set to PRESENT).
- `hardware/crypto_pkg.sv`      — shared Verilog package (S-box set to PRESENT).

## Reproducing the vectors
```
cd software
PYTHONPATH=. python3 generate_vectors.py
```
Every vector encrypts to a 140-bit container, decrypts back to the original
plaintext, and passes the 4-bit integrity check.

## Note
The round key schedule applies its own byte-level nonlinear mapping; the paper's
differential/linear analysis concerns the data-path substitution layer, which uses
the PRESENT S-box above.
