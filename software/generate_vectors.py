# LiSP reference test-vector generator
# cipher.py  : LiSP core (PRESENT S-box, 8 rounds) -> 140-bit container
# key_schedule.py : plaintext-seed + shared-key round-key derivation
import cipher, key_schedule as ks

POSITIONS = [3, 9, 17, 31, 44, 58, 77, 101]          # 8 fixed seed positions (first block)
TEST_KEY  = [0x2B,0x7E,0x15,0x16,0x28,0xAE,0xD2,0xA6,
             0xAB,0xF7,0x15,0x88,0x09,0xCF,0x4F,0x3C]  # test key only (FIPS-197), not part of design

def round_keys_as_ints(keys):
    return [sum(b << (8*(15-i)) for i, b in enumerate(k)) for k in keys[1:9]]

def encrypt_block(pt_int):
    seed, rk = ks.prepare_block(f"{pt_int:0128b}", POSITIONS, TEST_KEY)
    rki = round_keys_as_ints(rk)
    ct140 = cipher.encrypt(pt_int, rki, seed, POSITIONS)
    pt_rec, seed_rec, hash_ok = cipher.decrypt(ct140, rki, POSITIONS)
    return seed, ct140, pt_rec, hash_ok

VECTORS = [
    0x00112233445566778899AABBCCDDEEFF,   # Table 6, row 1
    0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF,   # Table 6, row 2
    0x00000000000000000000000000000000,   # Table 6, row 3
    0x0123456789ABCDEF0123456789ABCDEF,   # additional
    0x80000000000000000000000000000000,   # additional (single-bit)
]

lines = []
lines.append("LiSP Reference Test Vectors")
lines.append("S-box: PRESENT [C,5,6,B,9,0,A,D,3,E,F,8,4,7,1,2]   Rounds: 8   Block: 128-bit   Output: 140-bit")
lines.append("Test key (hex): 2B7E1516 28AED2A6 ABF71588 09CF4F3C")
lines.append("Seed positions (first block): " + str(POSITIONS))
lines.append("Container = 128-bit ciphertext + 8-bit seed + 4-bit integrity tag, interleaved at fixed positions.")
lines.append("="*92)
for i, pt in enumerate(VECTORS, 1):
    seed, ct, rec, ok = encrypt_block(pt)
    status = "OK" if rec == pt else "FAIL"
    lines.append(f"Vector {i}")
    lines.append(f"  Plaintext (128b)   : {pt:032X}")
    lines.append(f"  Seed (8b)          : {seed} (0x{seed:02X})")
    lines.append(f"  Ciphertext (140b)  : {ct:035X}")
    lines.append(f"  Decryption recovers: {rec:032X}  [{status}]")
    lines.append(f"  Integrity verified : {ok}")
    lines.append("-"*92)
open('test_vectors.txt','w').write("\n".join(lines))
print("\n".join(lines))
