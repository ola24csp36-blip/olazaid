# cipher_v2.py — الخوارزمية الثانية
# المفاتيح من key_schedule بنفس آلية الخوارزمية الأولى
# الـ seed يُدمج في CT بنفس مواقع الاستخراج من PT
# الـ hash يُدمج في CT بمواقع مشتقة من الـ seed (مختلفة عن مواقع الـ seed)

# ============================================================
# دوال التبديل (Permutation)
# ============================================================

def odd_even_permutation(block128):
    bits = [(block128 >> i) & 1 for i in range(128)]
    odd_bits  = [bits[i] for i in range(1, 128, 2)]
    even_bits = [bits[i] for i in range(0, 128, 2)]
    result = 0
    for i, bit in enumerate(odd_bits + even_bits):
        result |= (bit << (127 - i))
    return result

def inverse_odd_even_permutation(block128):
    bits = [(block128 >> (127 - i)) & 1 for i in range(128)]
    result_bits = [0] * 128
    for i in range(64):
        result_bits[1 + i*2] = bits[i]
        result_bits[i*2]     = bits[64 + i]
    result = 0
    for i, bit in enumerate(result_bits):
        result |= (bit << i)
    return result

def permute_8bits_odd_even(b):
    bits = [(b >> i) & 1 for i in range(8)]
    p = [bits[i] for i in range(1,8,2)] + [bits[i] for i in range(0,8,2)]
    result = 0
    for i, bit in enumerate(p):
        result |= (bit << (7 - i))
    return result

def inverse_permute_8bits_odd_even(b):
    bits = [(b >> (7 - i)) & 1 for i in range(8)]
    r = [0] * 8
    for i in range(4): r[1 + i*2] = bits[i]
    for i in range(4): r[i*2]     = bits[4 + i]
    result = 0
    for i, bit in enumerate(r):
        result |= (bit << i)
    return result

def permute_8bits_even_odd(b):
    bits = [(b >> i) & 1 for i in range(8)]
    p = [bits[i] for i in range(0,8,2)] + [bits[i] for i in range(1,8,2)]
    result = 0
    for i, bit in enumerate(p):
        result |= (bit << (7 - i))
    return result

def inverse_permute_8bits_even_odd(b):
    bits = [(b >> (7 - i)) & 1 for i in range(8)]
    r = [0] * 8
    for i in range(4): r[i*2]     = bits[i]
    for i in range(4): r[1 + i*2] = bits[4 + i]
    result = 0
    for i, bit in enumerate(r):
        result |= (bit << i)
    return result

def permute_64bits_4odd_4even(val64):
    bits = [(val64 >> i) & 1 for i in range(64)]
    result_bits = []
    for i in range(0, 64, 8):
        result_bits += [bits[i+j] for j in range(8) if (i+j) % 2 == 0]
        result_bits += [bits[i+j] for j in range(8) if (i+j) % 2 == 1]
    result = 0
    for idx, bit in enumerate(result_bits[:64]):
        result |= (bit << (63 - idx))
    return result

def inverse_permute_64bits_4odd_4even(val64):
    bits = [(val64 >> (63 - i)) & 1 for i in range(64)]
    result_bits = [0] * 64
    bit_idx = 0
    for i in range(0, 64, 8):
        for pos in [i+j for j in range(8) if (i+j) % 2 == 0]:
            result_bits[pos] = bits[bit_idx]; bit_idx += 1
        for pos in [i+j for j in range(8) if (i+j) % 2 == 1]:
            result_bits[pos] = bits[bit_idx]; bit_idx += 1
    result = 0
    for i, bit in enumerate(result_bits):
        result |= (bit << i)
    return result

def permute_64bits_2odd_2even(val64):
    bits = [(val64 >> i) & 1 for i in range(64)]
    result_bits = []
    for i in range(0, 64, 4):
        result_bits += [bits[i+j] for j in range(4) if (i+j) % 2 == 1][:2]
        result_bits += [bits[i+j] for j in range(4) if (i+j) % 2 == 0][:2]
    result = 0
    for idx, bit in enumerate(result_bits[:64]):
        result |= (bit << (63 - idx))
    return result

def inverse_permute_64bits_2odd_2even(val64):
    bits = [(val64 >> (63 - i)) & 1 for i in range(64)]
    result_bits = [0] * 64
    bit_idx = 0
    for i in range(0, 64, 4):
        for pos in [i+j for j in range(4) if (i+j) % 2 == 1][:2]:
            result_bits[pos] = bits[bit_idx]; bit_idx += 1
        for pos in [i+j for j in range(4) if (i+j) % 2 == 0][:2]:
            result_bits[pos] = bits[bit_idx]; bit_idx += 1
    result = 0
    for i, bit in enumerate(result_bits):
        result |= (bit << i)
    return result

def extract_odd_bits_64(val128):
    bits = [(val128 >> i) & 1 for i in range(128)]
    result = 0
    for i, bit in enumerate([bits[i] for i in range(1, 128, 2)]):
        result |= (bit << (63 - i))
    return result

def extract_even_bits_64(val128):
    bits = [(val128 >> i) & 1 for i in range(128)]
    result = 0
    for i, bit in enumerate([bits[i] for i in range(0, 128, 2)]):
        result |= (bit << (63 - i))
    return result

def process_64bits_oe(val64):
    result = 0
    for i in range(8):
        result |= (permute_8bits_odd_even((val64 >> (i*8)) & 0xFF) << (i*8))
    return result

def inverse_process_64bits_oe(val64):
    result = 0
    for i in range(8):
        result |= (inverse_permute_8bits_odd_even((val64 >> (i*8)) & 0xFF) << (i*8))
    return result

def process_64bits_eo(val64):
    result = 0
    for i in range(8):
        result |= (permute_8bits_even_odd((val64 >> (i*8)) & 0xFF) << (i*8))
    return result

def inverse_process_64bits_eo(val64):
    result = 0
    for i in range(8):
        result |= (inverse_permute_8bits_even_odd((val64 >> (i*8)) & 0xFF) << (i*8))
    return result

def interleave_2bits(v1, v2):
    b1 = [(v1 >> i) & 1 for i in range(64)]
    b2 = [(v2 >> i) & 1 for i in range(64)]
    result_bits = []
    for i in range(0, 64, 2):
        result_bits += [b1[i], b1[i+1], b2[i], b2[i+1]]
    result = 0
    for idx, bit in enumerate(result_bits[:128]):
        result |= (bit << (127 - idx))
    return result

def deinterleave_2bits(val128):
    bits = [(val128 >> (127 - i)) & 1 for i in range(128)]
    b1, b2 = [], []
    for i in range(0, 128, 4):
        b1 += [bits[i], bits[i+1]]
        b2 += [bits[i+2], bits[i+3]]
    v1 = v2 = 0
    for i, bit in enumerate(b1[:64]): v1 |= (bit << i)
    for i, bit in enumerate(b2[:64]): v2 |= (bit << i)
    return v1, v2

def rearrange_key_even_odd(key128):
    return (extract_even_bits_64(key128) << 64) | extract_odd_bits_64(key128)

# ============================================================
# جولة التشفير وفك التشفير
# ============================================================

# ============================================================
# طبقة S-box اللاخطّية (الإضافة الوحيدة في بنية الثانية)
# ============================================================
SBOX     = [0xC,0x5,0x6,0xB,0x9,0x0,0xA,0xD,0x3,0xE,0xF,0x8,0x4,0x7,0x1,0x2]
SBOX_INV = [0x5,0xE,0xF,0x8,0xC,0x1,0x2,0xD,0xB,0x4,0x6,0x3,0x0,0x7,0x9,0xA]
def sbox_layer_int(x128):
    out=0
    for i in range(32):
        nib=(x128>>(i*4))&0xF
        out|=(SBOX[nib]<<(i*4))
    return out
def sbox_layer_inv_int(x128):
    out=0
    for i in range(32):
        nib=(x128>>(i*4))&0xF
        out|=(SBOX_INV[nib]<<(i*4))
    return out

def pLayer(x):
    """طبقة إبدال ناشرة (PRESENT): تنشر خرج كل صندوق على صناديق مختلفة"""
    out=0
    for i in range(128):
        if (x>>i)&1:
            j = 127 if i==127 else (i*32)%127
            out|=(1<<j)
    return out
def pLayer_inv(x):
    out=0
    for j in range(128):
        if (x>>j)&1:
            i = 127 if j==127 else (j*4)%127
            out|=(1<<i)
    return out

def _precompute_key(round_key):
    """
    يحسب المفاتيح المشتقة مرة واحدة لكل جولة
    يوفر 128 XOR لكل جولة
    """
    key_odd  = extract_odd_bits_64(round_key)
    key_even = extract_even_bits_64(round_key)
    key_lo   = round_key & ((1 << 64) - 1)
    key_hi   = round_key >> 64
    # دمج XOR: A ^ key_lo ^ key_odd = A ^ (key_lo ^ key_odd)
    ka = key_lo  ^ key_odd   # مفتاح الفرع A المدمج
    kb = key_hi  ^ key_even  # مفتاح الفرع B المدمج
    return key_odd, key_even, ka, kb

def encryption_round(block128, round_key):
    key_odd, key_even, ka, kb = _precompute_key(round_key)
    block128 = sbox_layer_int(block128)          # (إضافة) الطبقة اللاخطّية
    block128 = pLayer(block128)                  # (إضافة) طبقة الانتشار الناشرة
    OE  = odd_even_permutation(block128)
    A   = (OE & ((1 << 64) - 1)) ^ ka   # دمج OE^key_lo ثم ^key_odd في خطوة واحدة
    B   = (OE >> 64)              ^ kb   # دمج OE^key_hi ثم ^key_even في خطوة واحدة
    Aae = permute_64bits_4odd_4even(process_64bits_oe(A)) ^ key_even
    Bbo = permute_64bits_2odd_2even(process_64bits_eo(B)) ^ key_odd
    return interleave_2bits(Aae, Bbo) ^ rearrange_key_even_odd(round_key)

def decryption_round(cipher128, round_key):
    key_odd, key_even, ka, kb = _precompute_key(round_key)
    AB       = cipher128 ^ rearrange_key_even_odd(round_key)
    Aae, Bbo = deinterleave_2bits(AB)
    B = inverse_process_64bits_eo(inverse_permute_64bits_2odd_2even(Bbo ^ key_odd))  ^ kb
    A = inverse_process_64bits_oe(inverse_permute_64bits_4odd_4even(Aae ^ key_even)) ^ ka
    block128 = inverse_odd_even_permutation((B << 64) | A)
    block128 = pLayer_inv(block128)              # (إضافة) عكس طبقة الانتشار
    return sbox_layer_inv_int(block128)          # (إضافة) عكس الطبقة اللاخطّية


# ============================================================
# دالة الـ Hash — نفس hashing_v2.py بالضبط (مدخل 136 بت: CT_enc + seed)
# ============================================================

def _split_into_MN_136(value_136):
    M = (value_136 >> 68) & ((1 << 68) - 1)
    N = value_136 & ((1 << 68) - 1)
    return M, N

def _split_odd_even_68(value_68):
    bits = [(value_68 >> i) & 1 for i in range(68)]
    e = 0
    for i, bit in enumerate([bits[i] for i in range(0, 68, 2)][:34]):
        e |= (bit << (33 - i))
    o = 0
    for i, bit in enumerate([bits[i] for i in range(1, 68, 2)][:34]):
        o |= (bit << (33 - i))
    return e, o

def _split_into_2bit_chunks(value_34):
    chunks = []
    for i in range(17):
        chunks.append((value_34 >> (i * 2)) & 0b11)
    chunks.reverse()
    return chunks

def _compute_hash_from_chunks(H):
    H13   = H[0]  ^ H[2]
    H24   = H[1]  ^ H[3]
    H57   = H[4]  ^ H[6]
    H68   = H[5]  ^ H[7]
    H911  = H[8]  ^ H[10]
    H1012 = H[9]  ^ H[11]
    H1315 = H[12] ^ H[14]
    H1416 = H[13] ^ H[15]
    H171  = H[16] ^ H[0]
    HH1   = H13   ^ H24
    HH2   = H57   ^ H68
    HH3   = H911  ^ H1012
    HH4   = H1315 ^ H1416
    HH5   = H171  ^ H13
    HH12  = HH1   ^ HH2
    HH34  = HH3   ^ HH4
    HH125 = HH12  ^ HH5
    HHH1  = HH34  ^ HH125
    return (HH125 ^ HHH1) & 0b11

def _compute_section_hash(value_68):
    e, o = _split_odd_even_68(value_68)
    MEHM = _compute_hash_from_chunks(_split_into_2bit_chunks(e))
    MOHM = _compute_hash_from_chunks(_split_into_2bit_chunks(o))
    return (MEHM ^ MOHM) & 0b11

def compute_hash_4bit_136(ct136):
    """يحسب 4 بت hash من قيمة 136 بت (CT_enc 128 + seed 8) — نفس hashing_v2.py"""
    M, N = _split_into_MN_136(ct136)
    MHM = _compute_section_hash(M)
    NHN = _compute_section_hash(N)
    NHN_bit1 = (NHN >> 1) & 1
    NHN_bit0 = NHN & 1
    MHM_bit1 = (MHM >> 1) & 1
    MHM_bit0 = MHM & 1
    return (NHN_bit1 << 3) | (MHM_bit1 << 2) | (NHN_bit0 << 1) | MHM_bit0


# ============================================================
# توزيع seed و hash و CT_enc على حاوية 140 بت
# ============================================================

TOTAL_BITS = 140
SEED_BITS  = 8
HASH_BITS  = 4
CT_BITS    = 128

def derive_hash_positions(seed_positions, total_bits=TOTAL_BITS):
    """
    مواقع الـ hash = seed_positions[:4] + 1، مع تجنب أي تصادم
    مع seed_positions أو مع hash_positions السابقة (انتقال للموقع التالي عند التصادم)
    """
    used = set(seed_positions)
    hash_positions = []
    for p in seed_positions[:HASH_BITS]:
        candidate = (p + 1) % total_bits
        while candidate in used or candidate in hash_positions:
            candidate = (candidate + 1) % total_bits
        hash_positions.append(candidate)
        used.add(candidate)
    return hash_positions

def _build_container(ct_enc, seed, hash_val, seed_positions, hash_positions):
    """
    يبني حاوية 140 بت:
    - seed_positions تأخذ بتات seed (MSB-first)
    - hash_positions تأخذ بتات hash (MSB-first)
    - باقي المواقع (128 موقع) تأخذ بتات ct_enc بالترتيب (MSB-first)
    """
    special = {}
    for i, p in enumerate(seed_positions[:SEED_BITS]):
        special[p] = ('seed', i)
    for i, p in enumerate(hash_positions[:HASH_BITS]):
        special[p] = ('hash', i)

    ct_bits   = [(ct_enc >> (CT_BITS-1-i)) & 1 for i in range(CT_BITS)]
    seed_bits = [(seed >> (SEED_BITS-1-i)) & 1 for i in range(SEED_BITS)]
    hash_bits = [(hash_val >> (HASH_BITS-1-i)) & 1 for i in range(HASH_BITS)]

    result_bits = []
    ct_idx = 0
    for pos in range(TOTAL_BITS):
        if pos in special:
            kind, idx = special[pos]
            result_bits.append(seed_bits[idx] if kind == 'seed' else hash_bits[idx])
        else:
            result_bits.append(ct_bits[ct_idx])
            ct_idx += 1

    result = 0
    for b in result_bits:
        result = (result << 1) | b
    return result

def _extract_from_container(container, seed_positions, hash_positions):
    """يستخرج (ct_enc, seed, hash_val) من حاوية 140 بت"""
    special = {}
    for i, p in enumerate(seed_positions[:SEED_BITS]):
        special[p] = ('seed', i)
    for i, p in enumerate(hash_positions[:HASH_BITS]):
        special[p] = ('hash', i)

    bits = [(container >> (TOTAL_BITS-1-i)) & 1 for i in range(TOTAL_BITS)]

    seed_bits = [0]*SEED_BITS
    hash_bits = [0]*HASH_BITS
    ct_bits   = []

    for pos in range(TOTAL_BITS):
        if pos in special:
            kind, idx = special[pos]
            if kind == 'seed':
                seed_bits[idx] = bits[pos]
            else:
                hash_bits[idx] = bits[pos]
        else:
            ct_bits.append(bits[pos])

    seed = 0
    for b in seed_bits: seed = (seed << 1) | b
    hashv = 0
    for b in hash_bits: hashv = (hashv << 1) | b
    ct = 0
    for b in ct_bits: ct = (ct << 1) | b

    return ct, seed, hashv


# ============================================================
# التشفير الكامل
# ============================================================

def encrypt(plaintext_int, round_keys, seed, positions):
    """
    PT (128) → 8 جولات → CT_enc (128)
    تكوين CT_136 منطقياً = CT_enc + seed (في مواقع positions) لحساب الـ hash
    hash (4 بت) = compute_hash(CT_136)
    توزيع seed و hash و CT_enc على حاوية 140 بت (بدون فقد أي بت):
        - positions[:8]            ← seed
        - hash_positions           ← hash
        - باقي 128 موقع            ← CT_enc بالترتيب

    يعيد: ct_final (140 بت)
    """
    block = plaintext_int
    for rk in round_keys[:8]:
        block = encryption_round(block, rk)
    # block = CT_enc (128 بت)

    # تكوين CT_136 منطقياً (لحساب الـ hash فقط): دمج seed في مواقعه ضمن حاوية 136 بت
    ct_136_for_hash, _ = embed_bits_in_positions_136(block, seed, positions)
    hash_4bit = compute_hash_4bit_136(ct_136_for_hash)

    hash_positions = derive_hash_positions(positions)

    ct_final = _build_container(block, seed, hash_4bit, positions, hash_positions)
    return ct_final


def decrypt(ct_final, round_keys, positions):
    """
    CT_final (140) → استخراج (CT_enc, seed, hash) → إعادة بناء CT_136 للتحقق →
    8 جولات عكسية على CT_enc → PT

    يعيد: (plaintext_int, seed, hash_valid)
    """
    hash_positions = derive_hash_positions(positions)

    ct_enc, seed, embedded_hash = _extract_from_container(ct_final, positions, hash_positions)

    ct_136_for_hash, _ = embed_bits_in_positions_136(ct_enc, seed, positions)
    computed_hash = compute_hash_4bit_136(ct_136_for_hash)
    hash_valid = (embedded_hash == computed_hash)

    block = ct_enc
    for rk in reversed(round_keys[:8]):
        block = decryption_round(block, rk)

    return block, seed, hash_valid


def embed_bits_in_positions_136(ct_enc_128, seed_8bit, positions):
    """
    دالة مساعدة: تبني قيمة 136 بت منطقية (CT_enc بحاوية 136 + دمج seed في مواقعه)
    تُستخدم فقط لحساب الـ hash بنفس منطق hashing_v2.py الأصلي على مدخل 136 بت
    (هذه القيمة لا تُرسل، فقط لحساب الـ hash بشكل متطابق عند الطرفين)
    """
    container = ct_enc_128  # يمثَّل بنفس القيمة العددية ضمن حاوية 136 بت (8 أصفار MSB)
    original = []
    for i, pos in enumerate(positions[:8]):
        shift = 136 - 1 - pos
        original.append((container >> shift) & 1)
        bit = (seed_8bit >> (7 - i)) & 1
        container &= ~(1 << shift)
        container |= (bit << shift)
    return container, original
