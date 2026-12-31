# key_schedule.py
# ============================================================
# S-box 4-بت (16 مدخل) مُولَّد من عمليات التصميم:
#   أربع جولات متطابقة، في كلٍّ منها b0 ^= (b1 & b2) ثم دوران يساراً،
#   يعقبها XOR بالثابت 0x5.
# الخصائص: bijective, DU=4, LAT=4, degree=3, بلا نقاط ثابتة.
# sbox_byte(b): يطبّق الصندوق على نصفَي البايت.
# ============================================================

def rotl8(x, n): return ((x << n) | (x >> (8 - n))) & 0xFF
def rotr8(x, n): return ((x >> n) | (x << (8 - n))) & 0xFF
def bit_reverse8(x): return int(f"{x:08b}"[::-1], 2)
def swap_nibbles(x): return ((x & 0x0F) << 4) | ((x & 0xF0) >> 4)

SBOX     = [5, 4, 7, 8, 1, 0, 14, 3, 13, 10, 15, 6, 11, 12, 2, 9]
INV_SBOX = [5, 4, 14, 7, 1, 0, 11, 2, 3, 15, 9, 12, 13, 8, 6, 10]
assert all(INV_SBOX[SBOX[x]] == x for x in range(16)), "SBOX/INV mismatch"

def sbox_byte(b):
    return (SBOX[(b >> 4) & 0xF] << 4) | SBOX[b & 0xF]

def inv_sbox_byte(b):
    return (INV_SBOX[(b >> 4) & 0xF] << 4) | INV_SBOX[b & 0xF]

# =========================================
# استخراج الـ seed من 8 مواقع محددة في البلوك
# =========================================
def extract_seed(block128_bits, positions):
    seed = 0
    for p in positions:
        seed = (seed << 1) | int(block128_bits[p])
    return seed

# =========================================
# اشتقاق مواقع البلوك التالي (الدالة العشوائية: ضرب + XOR + modulo)
# =========================================
def derive_positions_from_seed(prev_seed, prev_round_keys):
    B = 0x11
    positions, used = [], set()
    V = prev_seed & 0xFF
    for i in range(8):
        val = (V ^ (i * B)) & 0xFF
        val = rotl8(val, 3)
        val = val ^ swap_nibbles(val)
        candidate = ((val * 7 + i * 13) ^ (prev_seed >> i)) % 128
        while candidate in used:
            candidate = (candidate + 11) % 128
        positions.append(candidate)
        used.add(candidate)
    return positions, val

def derive_mask_bits(prev_seed, prev_round_keys, position_val):
    mask = (position_val ^ prev_round_keys[3][0]) & 0xFF
    return f"{mask:08b}"

def derive_initial_mask(shared_key):
    mask = (shared_key[0] ^ shared_key[8]) & 0xFF
    return f"{mask:08b}"

# =========================================
# سلسلة التحويلات الداخلية (فيها AND ذاتية: s9 = s2 & s5)
# تأخذ البذرة 8-بت وتُكمل الاشتقاق إلى 16 بايت = 128 بت
# =========================================
def transformation_sequence(seed):
    s = [0] * 17
    s[1]  = seed
    s[2]  = (~s[1]) & 0xFF
    s[3]  = rotl8(s[1], 1)
    s[4]  = rotr8(s[1], 1)
    s[5]  = rotl8(s[1], 2)
    s[6]  = rotr8(s[1], 1)
    s[7]  = s[1] ^ 0b10101010
    s[8]  = s[7] ^ s[3]
    s[9]  = s[2] & s[5]
    s[10] = ((s[2] & 0xF0) | (s[8] & 0x0F)) ^ ((s[3] & 0xF0) | (s[6] & 0x0F))
    s[11] = swap_nibbles(s[10])
    s[12] = bit_reverse8(s[11])
    s[13] = s[11] ^ s[12]
    s[14] = ((s[3] & 0xF0) | (s[7] & 0x0F)) ^ ((s[1] & 0xF0) | (s[5] & 0x0F))
    s[15] = s[11] ^ s[14]
    s[16] = s[1]  ^ s[12]
    return s[1:]

# =========================================
# بناء K0:
#   البذرة تُكمل الاشتقاق وحدها إلى مفتاح رئيسي 128 بت،
#   ثم XOR مع المفتاح المشترك، ثم صندوق الاستبدال.
# =========================================
def build_K0(seed, shared_key):
    master = transformation_sequence(seed & 0xFF)
    return [sbox_byte((master[i] ^ shared_key[i]) & 0xFF) for i in range(16)]

# =========================================
# اشتقاق مفاتيح الجولات K1..K8 من K0
# استبدال واحد بكل مفتاح، في موضع مختلف، لكسر الخاصية الأفينية
# =========================================
def derive_round_keys(K0):
    keys = [K0.copy()]

    k1 = list(reversed(keys[-1])); k1[0], k1[8] = k1[8], k1[0]
    k1[2] = sbox_byte(k1[2]); keys.append(k1)

    k2 = keys[-1].copy(); k2[3], k2[11] = k2[11], k2[3]
    k2 = [bit_reverse8(b) for b in k2]
    k2[5] = sbox_byte(k2[5]); keys.append(k2)

    k3 = [b ^ 0xFF for b in reversed(keys[-1])]
    k3[7] = sbox_byte(k3[7]); keys.append(k3)

    k4 = [b ^ 0xFF for b in keys[-1]]; k4[5], k4[9] = k4[9], k4[5]
    k4[1] = sbox_byte(k4[1]); keys.append(k4)

    k5 = [bit_reverse8(b) for b in keys[-1]]
    k5[0], k5[12] = k5[12], k5[0]; k5[1], k5[13] = k5[13], k5[1]
    k5[9] = sbox_byte(k5[9]); keys.append(k5)

    k6 = keys[-1][8:] + keys[-1][:8]; k6[5], k6[9] = k6[9], k6[5]
    k6[3] = sbox_byte(k6[3]); keys.append(k6)

    k7 = keys[-1].copy(); k7[5], k7[9] = k7[9], k7[5]
    k7 = k7[8:] + k7[:8]
    k7[11] = sbox_byte(k7[11]); keys.append(k7)

    k8 = keys[-1].copy()
    k8[0], k8[12] = k8[12], k8[0]; k8[1], k8[13] = k8[13], k8[1]
    k8 = list(reversed(k8))
    k8[6] = sbox_byte(k8[6]); keys.append(k8)

    return keys

def prepare_block(pt_bits, positions, shared_key):
    seed = extract_seed(pt_bits, positions)
    K0   = build_K0(seed, shared_key)
    return seed, derive_round_keys(K0)