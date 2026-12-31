// ============================================================================
// crypto_pkg.sv
//
// Bit-exact primitives for the cipher defined by cipher.py / key_schedule.py.
//
// CONVENTION: every vector in this package is declared ascending, [0:N-1],
// so that Verilog bit/slice indices line up 1:1 with the Python bit-string
// indices (bits[0] is the first/most-significant character of the string,
// exactly as it is in the Python model). This lets every function below be
// read almost line-for-line against the Python it replaces.
// ============================================================================
package crypto_pkg;

  // --------------------------------------------------------------------
  // 4-bit S-box / inverse S-box
  // SBOX     = [12, 5, 6,11, 9, 0,10,13, 3,14,15, 8, 4, 7, 1, 2]  (PRESENT)
  // INV_SBOX = [ 5,14,15, 8,12, 1, 2,13,11, 4, 6, 3, 0, 7, 9,10]  (PRESENT)
  // --------------------------------------------------------------------
  function automatic [0:3] sbox4(input [0:3] x);
    case (x)
      4'd0 : sbox4 = 4'd12; 4'd1 : sbox4 = 4'd5;  4'd2 : sbox4 = 4'd6; 4'd3 : sbox4 = 4'd11;
      4'd4 : sbox4 = 4'd9; 4'd5 : sbox4 = 4'd0;  4'd6 : sbox4 = 4'd10;  4'd7 : sbox4 = 4'd13;
      4'd8 : sbox4 = 4'd3;  4'd9 : sbox4 = 4'd14; 4'd10: sbox4 = 4'd15;  4'd11: sbox4 = 4'd8;
      4'd12: sbox4 = 4'd4;  4'd13: sbox4 = 4'd7;  4'd14: sbox4 = 4'd1;  4'd15: sbox4 = 4'd2;
    endcase
  endfunction

  function automatic [0:3] invsbox4(input [0:3] x);
    case (x)
      4'd0 : invsbox4 = 4'd5; 4'd1 : invsbox4 = 4'd14; 4'd2 : invsbox4 = 4'd15; 4'd3 : invsbox4 = 4'd8;
      4'd4 : invsbox4 = 4'd12; 4'd5 : invsbox4 = 4'd1;  4'd6 : invsbox4 = 4'd2;  4'd7 : invsbox4 = 4'd13;
      4'd8 : invsbox4 = 4'd11;  4'd9 : invsbox4 = 4'd4;  4'd10: invsbox4 = 4'd6;  4'd11: invsbox4 = 4'd3;
      4'd12: invsbox4 = 4'd0;  4'd13: invsbox4 = 4'd7; 4'd14: invsbox4 = 4'd9;  4'd15: invsbox4 = 4'd10;
    endcase
  endfunction

  // sbox_byte(b): SBOX applied independently to hi/lo nibble of a byte
  function automatic [0:7] sbox_byte(input [0:7] b);
    sbox_byte = {sbox4(b[0:3]), sbox4(b[4:7])};
  endfunction

  function automatic [0:7] inv_sbox_byte(input [0:7] b);
    inv_sbox_byte = {invsbox4(b[0:3]), invsbox4(b[4:7])};
  endfunction

  // sub_bytes on a 64-bit round-state half: SBOX/INV_SBOX applied to every
  // nibble independently (== sbox_byte/inv_sbox_byte applied to every byte)
  function automatic [0:63] sub_bytes64(input [0:63] v, input use_inv);
    integer j;
    reg [0:63] o;
    begin
      for (j = 0; j < 8; j = j + 1)
        o[8*j +: 8] = use_inv ? inv_sbox_byte(v[8*j +: 8]) : sbox_byte(v[8*j +: 8]);
      sub_bytes64 = o;
    end
  endfunction

  // --------------------------------------------------------------------
  // 8-bit primitives used by the key schedule
  // --------------------------------------------------------------------
  function automatic [0:7] rotl8(input [0:7] x, input [2:0] n);
    rotl8 = (x << n) | (x >> (4'd8 - n));
  endfunction

  function automatic [0:7] rotr8(input [0:7] x, input [2:0] n);
    rotr8 = (x >> n) | (x << (4'd8 - n));
  endfunction

  function automatic [0:7] bitrev8(input [0:7] x);
    integer j;
    reg [0:7] o;
    begin
      for (j = 0; j < 8; j = j + 1) o[j] = x[7-j];
      bitrev8 = o;
    end
  endfunction

  function automatic [0:7] swap_nibbles(input [0:7] x);
    swap_nibbles = {x[4:7], x[0:3]};
  endfunction

  // --------------------------------------------------------------------
  // transformation_sequence(seed) -> s1..s16 packed as 16 bytes [0:127]
  // steps[i] (i=0..15) == s_(i+1) == result[8*i +: 8]
  // --------------------------------------------------------------------
  function automatic [0:127] transformation_sequence(input [0:7] seed);
    reg [0:7] s1,s2,s3,s4,s5,s6,s7,s8,s9,s10,s11,s12,s13,s14,s15,s16;
    begin
      s1  = seed;
      s2  = ~s1;
      s3  = rotl8(s1,3'd1);
      s4  = rotr8(s1,3'd1);
      s5  = rotl8(s1,3'd2);
      s6  = rotr8(s1,3'd1);
      s7  = s1 ^ 8'b10101010;
      s8  = s7 ^ s3;
      s9  = s2 & s5;
      s10 = ((s2 & 8'hF0) | (s8 & 8'h0F)) ^ ((s3 & 8'hF0) | (s6 & 8'h0F));
      s11 = swap_nibbles(s10);
      s12 = bitrev8(s11);
      s13 = s11 ^ s12;
      s14 = ((s3 & 8'hF0) | (s7 & 8'h0F)) ^ ((s1 & 8'hF0) | (s5 & 8'h0F));
      s15 = s11 ^ s14;
      s16 = s1 ^ s12;
      transformation_sequence = {s1,s2,s3,s4,s5,s6,s7,s8,s9,s10,s11,s12,s13,s14,s15,s16};
    end
  endfunction

  // --------------------------------------------------------------------
  // build_K0(seed, shared_key[0:127]) -> K0[0:127]   (16 bytes)
  // One-shot combinational key-schedule initializer (runs once per block,
  // during the LOAD cycle -- NOT part of the per-round on-the-fly update).
  // --------------------------------------------------------------------
  function automatic [0:127] build_K0(input [0:7] seed, input [0:127] shared_key);
    integer i;
    reg [0:7] state;
    reg [0:127] steps;
    reg [0:7] pre  [0:15];
    reg [0:7] fin  [0:15];
    reg [0:127] o;
    begin
      state = seed;
      for (i = 0; i < 16; i = i + 1) begin
        state = sbox_byte(state ^ shared_key[8*i +: 8]);
        state = rotl8(state, 3'd3);
      end
      steps = transformation_sequence(state);
      for (i = 0; i < 16; i = i + 1)
        pre[i] = sbox_byte(steps[8*i +: 8] ^ shared_key[8*i +: 8]);
      // sequential in-place update (matches Python loop order exactly,
      // including the wrap-around at i=15 which sees the *updated* fin[0])
      for (i = 0; i < 15; i = i + 1)
        fin[i] = sbox_byte(pre[i] ^ rotl8(pre[i+1], 3'd3));
      fin[15] = sbox_byte(pre[15] ^ rotl8(fin[0], 3'd3));
      for (i = 0; i < 16; i = i + 1) o[8*i +: 8] = fin[i];
      build_K0 = o;
    end
  endfunction

  // --------------------------------------------------------------------
  // On-the-fly round-key update: Kprev (round r-1) -> Knext (round r)
  // round_no selects which of the 8 fixed transforms (matches
  // derive_round_keys() in key_schedule.py exactly, byte for byte).
  // --------------------------------------------------------------------
  function automatic [0:127] next_round_key(input [3:0] round_no, input [0:127] kprev);
    integer i;
    reg [0:7] t [0:15];
    reg [0:7] u [0:15];
    reg [0:7] w [0:15];
    reg [0:7] tmp8;
    reg [0:127] o;
    begin
      for (i = 0; i < 16; i = i + 1) t[i] = kprev[8*i +: 8];

      case (round_no)
        4'd1: begin // k1 = reverse(K0); swap(0,8); sbox(2)
          for (i = 0; i < 16; i = i + 1) u[i] = t[15-i];
          tmp8 = u[0]; u[0] = u[8]; u[8] = tmp8;
          u[2] = sbox_byte(u[2]);
        end
        4'd2: begin // k2 = swap(3,11); bitrev(all); sbox(5)
          for (i = 0; i < 16; i = i + 1) u[i] = t[i];
          tmp8 = u[3]; u[3] = u[11]; u[11] = tmp8;
          for (i = 0; i < 16; i = i + 1) u[i] = bitrev8(u[i]);
          u[5] = sbox_byte(u[5]);
        end
        4'd3: begin // k3 = ~reverse(K2); sbox(7)
          for (i = 0; i < 16; i = i + 1) u[i] = ~t[15-i];
          u[7] = sbox_byte(u[7]);
        end
        4'd4: begin // k4 = ~K3; swap(5,9); sbox(1)
          for (i = 0; i < 16; i = i + 1) u[i] = ~t[i];
          tmp8 = u[5]; u[5] = u[9]; u[9] = tmp8;
          u[1] = sbox_byte(u[1]);
        end
        4'd5: begin // k5 = bitrev(K4); swap(0,12); swap(1,13); sbox(9)
          for (i = 0; i < 16; i = i + 1) u[i] = bitrev8(t[i]);
          tmp8 = u[0]; u[0] = u[12]; u[12] = tmp8;
          tmp8 = u[1]; u[1] = u[13]; u[13] = tmp8;
          u[9] = sbox_byte(u[9]);
        end
        4'd6: begin // k6 = rotate-halves(K5); swap(5,9); sbox(3)
          for (i = 0; i < 16; i = i + 1) u[i] = t[(i+8) % 16];
          tmp8 = u[5]; u[5] = u[9]; u[9] = tmp8;
          u[3] = sbox_byte(u[3]);
        end
        4'd7: begin // k7 = swap(5,9); rotate-halves; sbox(11)
          for (i = 0; i < 16; i = i + 1) w[i] = t[i];
          tmp8 = w[5]; w[5] = w[9]; w[9] = tmp8;
          for (i = 0; i < 16; i = i + 1) u[i] = w[(i+8) % 16];
          u[11] = sbox_byte(u[11]);
        end
        4'd8: begin // k8 = swap(0,12); swap(1,13); reverse; sbox(6)
          for (i = 0; i < 16; i = i + 1) w[i] = t[i];
          tmp8 = w[0]; w[0] = w[12]; w[12] = tmp8;
          tmp8 = w[1]; w[1] = w[13]; w[13] = tmp8;
          for (i = 0; i < 16; i = i + 1) u[i] = w[15-i];
          u[6] = sbox_byte(u[6]);
        end
        default: for (i = 0; i < 16; i = i + 1) u[i] = t[i];
      endcase

      for (i = 0; i < 16; i = i + 1) o[8*i +: 8] = u[i];
      next_round_key = o;
    end
  endfunction

  // --------------------------------------------------------------------
  // Fixed-k interleave helpers used by the round function
  // take_bits_interleaved(x,y,k)[:64] for k = 2,3,4 (x,y are 32 bits)
  // --------------------------------------------------------------------
  function automatic [0:63] interleave2(input [0:31] x, input [0:31] y);
    integer j;
    reg [0:63] o;
    begin
      for (j = 0; j < 16; j = j + 1) begin
        o[4*j   +: 2] = x[2*j +: 2];
        o[4*j+2 +: 2] = y[2*j +: 2];
      end
      interleave2 = o;
    end
  endfunction

  function automatic [0:63] interleave3(input [0:31] x, input [0:31] y);
    integer j;
    reg [0:63] o;
    begin
      for (j = 0; j < 10; j = j + 1) begin
        o[6*j   +: 3] = x[3*j +: 3];
        o[6*j+3 +: 3] = y[3*j +: 3];
      end
      o[60 +: 2] = x[30 +: 2];
      o[62 +: 2] = y[30 +: 2];
      interleave3 = o;
    end
  endfunction

  function automatic [0:63] interleave4(input [0:31] x, input [0:31] y);
    integer j;
    reg [0:63] o;
    begin
      for (j = 0; j < 8; j = j + 1) begin
        o[8*j   +: 4] = x[4*j +: 4];
        o[8*j+4 +: 4] = y[4*j +: 4];
      end
      interleave4 = o;
    end
  endfunction

  // merge_odd_even_positions(a,b): out[2i]=a[2i]; out[2i+1]=b[2i+1]
  function automatic [0:63] merge_odd_even(input [0:63] a, input [0:63] b);
    merge_odd_even = (a & 64'hAAAA_AAAA_AAAA_AAAA) | (b & 64'h5555_5555_5555_5555);
  endfunction

  // odd_then_even_positions(bits): {even-indexed bits}{odd-indexed bits}
  function automatic [0:63] odd_then_even(input [0:63] v);
    integer i;
    reg [0:63] o;
    begin
      for (i = 0; i < 32; i = i + 1) begin
        o[i]    = v[2*i];
        o[32+i] = v[2*i+1];
      end
      odd_then_even = o;
    end
  endfunction

  // --------------------------------------------------------------------
  // Seed <-> ciphertext embedding (I/O formatting, outside the round
  // datapath). positions_flat packs 8 position indices (0..135) as
  // 8-bit fields; seed_bits/embed are the 8 masked seed bits.
  // --------------------------------------------------------------------
  function automatic [0:7] pos_of(input [0:63] positions_flat, input integer k);
    pos_of = positions_flat[8*k +: 8];
  endfunction

  function automatic [0:135] embed_seed(input [0:127] ct128,
                                         input [0:7]   seed_bits,
                                         input [0:63]  positions_flat);
    integer i, k, j;
    reg [0:135] is_pos;
    reg [0:135] o;
    begin
      is_pos = 136'b0;
      for (k = 0; k < 8; k = k + 1) is_pos[pos_of(positions_flat,k)] = 1'b1;
      for (k = 0; k < 8; k = k + 1) o[pos_of(positions_flat,k)] = seed_bits[k];
      j = 0;
      for (i = 0; i < 136; i = i + 1)
        if (!is_pos[i]) begin
          o[i] = ct128[j];
          j = j + 1;
        end
      embed_seed = o;
    end
  endfunction

  function automatic [0:7] extract_seed_field(input [0:135] ct136, input [0:63] positions_flat);
    integer k;
    reg [0:7] o;
    begin
      for (k = 0; k < 8; k = k + 1) o[k] = ct136[pos_of(positions_flat,k)];
      extract_seed_field = o;
    end
  endfunction

  function automatic [0:127] strip_seed_field(input [0:135] ct136, input [0:63] positions_flat);
    integer i, k, j;
    reg [0:135] is_pos;
    reg [0:127] o;
    begin
      is_pos = 136'b0;
      for (k = 0; k < 8; k = k + 1) is_pos[pos_of(positions_flat,k)] = 1'b1;
      j = 0;
      for (i = 0; i < 136; i = i + 1)
        if (!is_pos[i]) begin
          o[j] = ct136[i];
          j = j + 1;
        end
      strip_seed_field = o;
    end
  endfunction

  // extract_seed(pt, positions): plaintext-side seed extraction (used only
  // to derive the block's own K0 -- the receiver instead recovers seed from
  // the ciphertext via extract_seed_field, as in main.py's rx_round_keys()).
  function automatic [0:7] extract_seed_pt(input [0:127] pt128, input [0:63] positions_flat);
    integer k;
    reg [0:7] o;
    begin
      for (k = 0; k < 8; k = k + 1) o[k] = pt128[pos_of(positions_flat,k)];
      extract_seed_pt = o;
    end
  endfunction

endpackage
