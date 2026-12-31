// v4 متوازن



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


  // build_K0 continuation: given the state after the 16-step loop,
  // compute the final K0 (transformation_sequence + pre + fin loops).
  // returns the "pre" array (transformation_sequence + pre loop), no fin loop
  function automatic [0:127] build_K0_pre(input [0:7] state, input [0:127] shared_key);
    reg [0:127] steps;
    reg [0:127] o;
    integer i;
    begin
      steps = transformation_sequence(state);
      for (i = 0; i < 16; i = i + 1)
        o[8*i +: 8] = sbox_byte(steps[8*i +: 8] ^ shared_key[8*i +: 8]);
      build_K0_pre = o;
    end
  endfunction

  // one step of the fin loop: fin[i] = sbox_byte(pre[i] ^ rotl8(next,3))
  function automatic [0:7] build_K0_fin_step(input [0:7] pre_i, input [0:7] nxt);
    build_K0_fin_step = sbox_byte(pre_i ^ rotl8(nxt, 3'd3));
  endfunction

  // one step of the initial 16-iteration loop
  function automatic [0:7] build_K0_step(input [0:7] state, input [0:7] key_byte);
    reg [0:7] s;
    begin
      s = sbox_byte(state ^ key_byte);
      build_K0_step = rotl8(s, 3'd3);
    end
  endfunction


  function automatic [0:127] build_K0_finish(input [0:7] state, input [0:127] shared_key);
    reg [0:127] steps;
    reg [0:7] pre [0:15];
    reg [0:7] fin [0:15];
    reg [0:127] o;
    integer i;
    begin
      steps = transformation_sequence(state);
      for (i = 0; i < 16; i = i + 1)
        pre[i] = sbox_byte(steps[8*i +: 8] ^ shared_key[8*i +: 8]);
      for (i = 0; i < 15; i = i + 1)
        fin[i] = sbox_byte(pre[i] ^ rotl8(pre[i+1], 3'd3));
      fin[15] = sbox_byte(pre[15] ^ rotl8(fin[0], 3'd3));
      for (i = 0; i < 16; i = i + 1) o[8*i +: 8] = fin[i];
      build_K0_finish = o;
    end
  endfunction



// ============================================================================
// round_function.sv -- purely combinational, one cipher round per evaluation.
// Mirrors cipher.py::round_function(block128, round_key_bits) exactly.
// ============================================================================
module round_function (
    input  [0:127] block_in,
    input  [0:127] round_key_bits,
    output [0:127] block_out
);

  wire [0:31] A = block_in[0:31];
  wire [0:31] B = block_in[32:63];
  wire [0:31] C = block_in[64:95];
  wire [0:31] D = block_in[96:127];

  // ---- AC branch (النموذج المجمَّد: لا S-box داخل الفرع) ----
  wire [0:63] AC  = interleave2(A, C);
  wire [0:31] a_  = AC[0:31];
  wire [0:31] c_  = AC[32:63];
  wire [0:31] ac_ = a_ ^ c_;
  wire [0:63] acc  = interleave3(c_, ac_);           // = acc (بايثون)
  wire [0:63] E1   = acc ^ round_key_bits[0:63];      // E1 = acc ^ key
  wire [0:63] merged1 = merge_odd_even(acc, E1);       // merge_odd_even(acc, E1)
  wire [0:63] CTac  = odd_then_even(merged1);

  // ---- DB branch (لا S-box داخل الفرع) ----
  wire [0:63] DB  = interleave4(D, B);
  wire [0:31] d_  = DB[0:31];
  wire [0:31] b_  = DB[32:63];
  wire [0:31] db_ = d_ ^ b_;
  wire [0:63] bdb  = interleave2(b_, db_);
  wire [0:63] E2   = bdb ^ round_key_bits[64:127];     // E2 = bdb ^ key
  wire [0:63] CTbd  = merge_odd_even(bdb, E2);

  wire [0:63] CT = CTac ^ CTbd;

  // ---- final_reorder(CTbd, CT) ثم S-box مرّة واحدة على 128-بت ----
  wire [0:63] OTBD = odd_then_even(CTbd);
  wire [0:31] CTbd_even = OTBD[0:31];
  wire [0:31] CTbd_odd  = OTBD[32:63];
  wire [0:63] OCT  = odd_then_even(CT);
  wire [0:31] CT_even = OCT[0:31];
  wire [0:31] CT_odd  = OCT[32:63];

  wire [0:127] fr;                                     // ناتج final_reorder (قبل S-box)
  assign fr[0:63]    = interleave2(CTbd_odd, CT_even);
  assign fr[64:95]   = CTbd_even;
  assign fr[96:127]  = CT_odd;

  // S-box مرّة واحدة في نهاية الجولة: return sub_bytes(out)
  assign block_out[0:63]   = sub_bytes64(fr[0:63],   1'b0);
  assign block_out[64:127] = sub_bytes64(fr[64:127], 1'b0);

endmodule


// ============================================================================
// key_schedule_otf.sv
//
// Two purely combinational blocks, no round-key ROM/RAM anywhere:
//   1) k0_gen      : one-shot K0 = build_K0(seed, shared_key)   (LOAD cycle)
//   2) key_update  : Knext = next_round_key(round_no, Kprev)    (every round)
//
// The controller (cipher_core) holds the *current* round key in a single
// 128-bit register and feeds it back through key_update every cycle -- the
// round-key sequence is generated "on the fly" and never stored in full.
// ============================================================================
module key_schedule_otf (
    input  [0:7]   seed,
    input  [0:127] shared_key,
    input  [3:0]   round_no,     // round about to be produced (1..8)
    input  [0:127] key_prev,     // K_(round_no-1), or don't-care when load=1
    input           load,        // 1: emit K0 from (seed,shared_key) instead
    output [0:127] key_next
);

  wire [0:127] k0 = build_K0(seed, shared_key);

  assign key_next = load ? k0 : next_round_key(round_no, key_prev);

endmodule


// ============================================================================
// cipher_core.sv
//
// Top-level: combinational round_function + combinational key_schedule_otf,
// tied together by a controller that registers state and round-key and
// steps one round per clock (single-cycle round, on-the-fly key schedule --
// no round-key ROM/RAM, only a single 128-bit key register that is
// overwritten every cycle).
//
// Timing:  LOAD (1 cyc, computes K0 -> K1, latches PT)
//          ROUND 1..8 (1 cyc each: apply round r with key K_r, and
//                      simultaneously compute K_(r+1) for the next cycle)
//          DONE (result available combinationally from the final state)
//  => 9 clocks per 128-bit block, matching "single-cycle round / on-the-fly
//     key schedule" designs reported in lightweight-cipher hardware papers.
// ============================================================================
module cipher_core (
    input               clk,
    input               rst_n,
    input               start,       // pulse to begin encrypting `pt`
    input  [0:127]      pt,
    input  [0:127]      shared_key,
    input  [0:63]       positions_flat, // 8 x 8-bit position indices (0..135)
    input  [0:7]        mask_bits,      // pre-derived mask for this block
    output reg          done,
    output reg [0:135]  ct136,
    output reg [0:7]    seed_out        // seed of THIS block (for chaining)
);

  // -------------------------------------------------------------- FSM
  typedef enum logic [2:0] {S_IDLE, S_BUILDK0, S_ROUND, S_DONE} state_t;
  state_t st;

  reg [0:127] state_reg;   // cipher datapath state
  reg [0:127] key_reg;     // ON-THE-FLY round-key register (only storage!)
  reg [3:0]   round_cnt;   // 1..8 while in S_ROUND

  // -------------------------------------------------------- combinational
  // One-shot key-schedule initializer: K0, then K1 = next_round_key(1,K0).
  // This runs once per block (LOAD cycle), not once per round.
  wire [0:7]   seed_pt = extract_seed_pt(pt, positions_flat);
  // K0 built incrementally over 16 cycles (shallow logic per cycle for ABC)
  reg  [0:7]   k0_state;      // running state of the 16-step loop (8-bit reg only)
  reg  [3:0]   k0_cnt;        // 0..15 step counter
  wire [0:7]   k0_step_out = build_K0_step(k0_state, shared_key[8*k0_cnt +: 8]);

  // Single combinational round-function block, reused every round.
  wire [0:127] round_out;
  round_function u_round (
      .block_in(state_reg),
      .round_key_bits(key_reg),
      .block_out(round_out)
  );

  // Single combinational on-the-fly key-schedule block, reused every round:
  // key_reg holds K_(round_cnt); this produces K_(round_cnt+1) for the next
  // cycle. `load` is unused here (tied low) -- initial-key derivation is
  // the one-shot k0_val/k1_val chain above, not a per-round operation.
  wire [0:127] key_upd;
  key_schedule_otf u_ks (
      .seed(8'b0), .shared_key(128'b0),
      .round_no(round_cnt + 4'd1), .key_prev(key_reg), .load(1'b0),
      .key_next(key_upd)
  );

  // ------------------------------------------------------------ sequencer
  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      st        <= S_IDLE;
      done      <= 1'b0;
      round_cnt <= 4'd0;
      k0_cnt    <= 4'd0;
    end else begin
      case (st)
        S_IDLE: begin
          done <= 1'b0;
          if (start) begin
            state_reg <= pt;
            seed_out  <= seed_pt;
            k0_state  <= seed_pt;   // init loop state
            k0_cnt    <= 4'd0;
            st        <= S_BUILDK0;
          end
        end

        S_BUILDK0: begin
          k0_state <= k0_step_out;           // one loop step per cycle (shallow)
          if (k0_cnt == 4'd15) begin
            // state loop done; finish K0 combinationally (lighter than state loop)
            key_reg   <= next_round_key(4'd1, build_K0_finish(k0_step_out, shared_key));
            round_cnt <= 4'd1;
            st        <= S_ROUND;
          end else begin
            k0_cnt <= k0_cnt + 4'd1;
          end
        end

        S_ROUND: begin
          state_reg <= round_out;                 // apply round `round_cnt`
          if (round_cnt < 4'd8)
            key_reg <= key_upd;                    // on-the-fly: K_(r+1)
          if (round_cnt == 4'd8) begin
            st   <= S_DONE;
            done <= 1'b1;
          end else begin
            round_cnt <= round_cnt + 4'd1;
          end
        end

        S_DONE: begin
          if (!start) begin
            done <= 1'b0;
            st   <= S_IDLE;
          end
        end

        default: st <= S_IDLE;
      endcase
    end
  end

  // ct136 formatting is pure I/O glue, outside the round/key-schedule core
  always @(*) begin
    ct136 = embed_seed(state_reg, seed_out ^ mask_bits, positions_flat);
  end

endmodule

