{# Elementwise mul across handed layouts (all lanes=d1):
   in0: rows[0,2,3] pack4 (innermost d3), in1: rows[0,2,3] pack1,
   out0: rows[0,3,2] pack4 (innermost d2).
   Loops: g3 (s3=d3%4 unrolled, last group peeled by a counter test)
   -> g2 groups (runtime; the tail group reuses the same body, segments in
   slots past d2 are skipped by a counter test and the store ds switches).
   A segment is a maximal channel range inside one out row with fixed d2,
   in0 row and in1 row. in0 is read through R_CYCLIC shifted by (a-b) so its
   channels align with in1 lanes; ACC.RESHAPE (8 lanes/word) places products
   at out lanes, or ACC.ADD.FIRST when the first segment already aligns.
   Segments whose shift is not near a multiple of 16 use a per-channel
   scalar multiply reshaped one lane at a time. #}
{% set L = in0_d1 %}
{% set D2 = in0_d2 %}
{% set D3 = in0_d3 %}
{% set is_col = (broadcast == 'col') %}
{% set rows_run = (L * 4 + 127) // 128 %}
{% set rows_in1 = (L + 127) // 128 %}
{% set stride0_1 = ((D3 + 3) // 4) * rows_run %}
{% set stride1_1 = D3 * rows_in1 %}
{% set full_g2 = D2 // 4 %}
{% set rem2 = D2 % 4 %}
{% set rem3 = D3 % 4 %}
{% set active_tail_rows = (L * rem2 + 127) // 128 if rem2 else rows_run %}
{% set uid = namespace(n=0) %}
{% set generic_col = is_col and rows_run >= 5 %}
{% set ptrstate = namespace(d1=0, d0=0, shift=0) %}

{% macro inc_total(reg, n) %}
{% for i in range((n + 254) // 255) %}
        INC {{reg}} {{255 if n - i * 255 > 255 else n - i * 255}} ;;
{% endfor %}
{% endmacro %}

{% macro dec_total(reg, n) %}
{% for i in range((n + 254) // 255) %}
        DEC {{reg}} {{255 if n - i * 255 > 255 else n - i * 255}} ;;
{% endfor %}
{% endmacro %}

{% macro incdec(reg, diff) %}
{% if diff > 0 %}{{inc_total(reg, diff)}}{% elif diff < 0 %}{{dec_total(reg, -diff)}}{% endif %}
{% endmacro %}

{% macro ptr_setup(tmp, base, n) %}
        SET {{tmp}} {{base}} ;;
    {{inc_total(tmp, n)}}
{% endmacro %}

{% macro zero_pair(src_imm, dst_imm) %}
        SET LR14 CR0 ; SET LR15 CR0 ; SET LR12 CR0 ;;
        SET LR13 CR0 ;;
        ADDBI LRD14 {{src_imm % 256}} ; ADDBI LRD12 {{dst_imm % 256}} ;;
{% endmacro %}

{% macro reshape_setup(src_imm, dst_imm) %}
        SET LR14 {{cr.indices_lo}} ; SET LR15 {{cr.indices_hi}} ; SET LR12 {{cr.indices_lo}} ;;
        SET LR13 {{cr.indices_hi}} ;;
        ADDBI LRD14 {{src_imm % 256}} ; ADDBI LRD12 {{dst_imm % 256}} ;;
{% endmacro %}

{% macro seg_code(s3, slot2, ch0, length, dst, first_seg) %}
{% set a = (s3 * L + ch0) % 128 %}
{% set b = ch0 % 128 %}
{% set shift = (a - b) % 512 %}
{% set d16 = shift % 16 %}
{% set valid = (d16 <= 3) or (d16 >= 13) %}
{% set delta0 = slot2 * stride0_1 + ((s3 * L + ch0) // 128 - (s3 * L) // 128) %}
{% set delta1 = (ch0 // 128) if is_col else (slot2 * stride1_1 + ch0 // 128) %}
{% if valid %}
    {{incdec('LR11', delta0 - ptrstate.d0)}}{% set ptrstate.d0 = delta0 %}
        LD.MULT.CYCLIC LR11 {{cr.in0}} LR8 {% if is_col %}; SET LR0 LR3{% endif %} ;;
{% if is_col %}{{inc_total('LR0', delta1)}}{% else %}{{inc_total('LR0', delta1 - ptrstate.d1)}}{% set ptrstate.d1 = delta1 %}{% endif %}
        LD.MULT R0 LR0 {{cr.in1}} ; SET LR10 CR0 ;;
    {{incdec('LR9', shift - ptrstate.shift)}}{% set ptrstate.shift = shift %}
{% if first_seg and dst == b %}
        MULT.RC.VV LR9 R0 0 LR8 {{cr.ds128}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% else %}
{% set n8 = length // 8 %}
{% set rem = length % 8 %}
{% set uid.n = uid.n + 1 %}
{% if n8 %}
    {{reshape_setup(b, dst)}}
        INC LR10 {{8 * n8}} ;;
    ckloop{{uid.n}}:
        MULT.RC.VV LR9 R0 0 LR8 {{cr.ds128}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD14 LRD12 0 ; DEC LR10 8 ;;
        ADDBI LRD14 8 ; ADDBI LRD12 8 ; BLT.S CR0 LR10 ckloop{{uid.n}} ;;
{% endif %}
{% if rem %}
{% set uid.n = uid.n + 1 %}
    {{zero_pair(b + 8 * n8, dst + 8 * n8)}}
        INC LR10 {{rem}} ;;
    ctloop{{uid.n}}:
        MULT.RC.VV LR9 R0 0 LR8 {{cr.ds128}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD14 LRD12 7 ; DEC LR10 1 ;;
        ADDBI LRD14 1 ; ADDBI LRD12 1 ; BLT.S CR0 LR10 ctloop{{uid.n}} ;;
{% endif %}
{% endif %}
{% else %}
    {{incdec('LR11', delta0 - ptrstate.d0)}}{% set ptrstate.d0 = delta0 %}
        LD.MULT R0 LR11 {{cr.in0}} {% if is_col %}; SET LR0 LR3{% endif %} ;;
{% if is_col %}{{inc_total('LR0', delta1)}}{% else %}{{inc_total('LR0', delta1 - ptrstate.d1)}}{% set ptrstate.d1 = delta1 %}{% endif %}
        LD.MULT.CYCLIC LR0 {{cr.in1}} LR8 ; SET LR10 CR0 ;;
{% if a %}        INC LR10 {{a}} ;;
{% endif %}
{% set uid.n = uid.n + 1 %}
    {{zero_pair(b, dst)}}
        SET LR9 CR0 ;;
        INC LR9 {{length}} ;;
    fbloop{{uid.n}}:
        MULT.RC.VE LR8 LR10 0 LR8 {{cr.ds128}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD14 LRD12 7 ; DEC LR9 1 ;;
        ADDBI LRD14 1 ; ADDBI LRD12 1 ; INC LR10 1 ; BLT.S CR0 LR9 fbloop{{uid.n}} ;;
        SET LR9 CR0 ;;
    {{inc_total('LR9', ptrstate.shift)}}
{% endif %}
{% endmacro %}

{% macro cstore(r, s3, tds) %}
        BEQ LR5 {{cr.packed2}}.L tailstS{{s3}}R{{r}} ;;
{% set dsc = cr.ds_last_full if r == rows_run - 1 else cr.ds128 %}
        ACTIVATE.QUANTIZE identity {{dsc}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
        B stendS{{s3}}R{{r}} ;;
    tailstS{{s3}}R{{r}}:
        ACTIVATE.QUANTIZE identity {{tds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
    stendS{{s3}}R{{r}}:
        INC LR4 1 ;;
{% endmacro %}

{% macro store_row(r, s3) %}
{% if rem2 == 0 %}
{% set dsc = cr.ds_last_full if r == rows_run - 1 else cr.ds128 %}
        ACTIVATE.QUANTIZE identity {{dsc}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
        INC LR4 1 ;;
{% elif r < active_tail_rows - 1 %}
        ACTIVATE.QUANTIZE identity {{cr.ds128}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
        INC LR4 1 ;;
{% elif r == active_tail_rows - 1 %}
    {{cstore(r, s3, cr.ds_last_tail)}}
{% else %}
    {{cstore(r, s3, cr.ds0)}}
{% endif %}
{% endmacro %}

{% macro row_body(r, s3) %}
        SET LR11 LR2 ; SET LR9 CR0 ; SET LR0 LR3 ;;
{% set ptrstate.d0 = 0 %}{% set ptrstate.d1 = 0 %}{% set ptrstate.shift = 0 %}
{% set p_lo = r * 128 %}
{% set p_hi = (r + 1) * 128 %}
{% set segs = namespace(list=[]) %}
{% for slot2 in range(4) %}
{% set ch_lo = p_lo - slot2 * L %}
{% if ch_lo < 0 %}{% set ch_lo = 0 %}{% endif %}
{% set ch_hi = p_hi - slot2 * L %}
{% if ch_hi > L %}{% set ch_hi = L %}{% endif %}
{% if ch_hi > ch_lo %}
{% set starts = namespace(list=[ch_lo]) %}
{% for k in range(3) %}
{% set c1 = k * 128 %}
{% if c1 > ch_lo and c1 < ch_hi and c1 not in starts.list %}{% set _x = starts.list.append(c1) %}{% endif %}
{% set c2 = k * 128 + ((128 - s3 * L % 128) % 128) %}
{% if c2 > ch_lo and c2 < ch_hi and c2 not in starts.list %}{% set _x = starts.list.append(c2) %}{% endif %}
{% endfor %}
{% set sorted_starts = starts.list | sort %}
{% for i in range(sorted_starts|length) %}
{% set st = sorted_starts[i] %}
{% set en = sorted_starts[i + 1] if i + 1 < sorted_starts|length else ch_hi %}
{% set _x = segs.list.append((slot2, st, en - st, slot2 * L + st - p_lo)) %}
{% endfor %}
{% endif %}
{% endfor %}
{% for seg in segs.list %}
{% if rem2 and seg[0] >= rem2 %}
        BEQ LR5 {{cr.packed2}}.L segskipS{{s3}}R{{r}}I{{seg[0]}}I{{seg[1]}} ;;
    {{seg_code(s3, seg[0], seg[1], seg[2], seg[3], loop.index0 == 0)}}
    segskipS{{s3}}R{{r}}I{{seg[0]}}I{{seg[1]}}:
{% else %}
    {{seg_code(s3, seg[0], seg[1], seg[2], seg[3], loop.index0 == 0)}}
{% endif %}
{% endfor %}
    {{store_row(r, s3)}}
{% endmacro %}

{% macro group_body(s3) %}
{% for r in range(rows_run) %}
    {{row_body(r, s3)}}
{% endfor %}
{% endmacro %}

{% macro section(s3) %}
{% if rem3 and s3 >= rem3 %}
        BEQ LR6 {{cr.packed2}}.H secskip{{s3}} ;;
{% endif %}
{% set slot_off = (s3 * L) // 128 %}
        SET LR2 LR1 ; SET LR3 LR7 ; SET LR5 CR0 ;;
{% if slot_off %}        INC LR2 {{slot_off}} ;;
{% endif %}
    g2loop{{s3}}:
    {{group_body(s3)}}
        ADD LR2 LR2 {{cr.stride0_4}} ;;
{% if not is_col %}{{inc_total('LR3', 4 * stride1_1)}}
{% endif %}
        INC LR5 1 ;;
        BLT.S LR5 {{cr.limits}}.L g2loop{{s3}} ;;
{% if not is_col %}        INC LR7 {{rows_in1}} ;;
{% endif %}
{% if rem3 and s3 >= rem3 %}
    secskip{{s3}}:
{% endif %}
{% endmacro %}

{% macro g_div128(val, c128, quot) %}
{% set uid.n = uid.n + 1 %}
    dloop{{uid.n}}:
        BLT.S {{val}} {{c128}} dend{{uid.n}} ;;
        SUB {{val}} {{val}} {{c128}} ;;
        INC {{quot}} 1 ;;
        B dloop{{uid.n}} ;;
    dend{{uid.n}}:
{% endmacro %}

{% macro g_clamp(dest, off) %}
{% set uid.n = uid.n + 1 %}
        SET {{dest}} LR2 ;;
    {{inc_total(dest, off)}}
        BLT.S {{dest}} CR0 gc{{uid.n}}a ;;
        SET LR14 CR0 ;;
    {{inc_total('LR14', L)}}
        BLT.S LR14 {{dest}} gc{{uid.n}}b ;;
        B gc{{uid.n}}c ;;
    gc{{uid.n}}a:
        SET {{dest}} CR0 ;;
        B gc{{uid.n}}c ;;
    gc{{uid.n}}b:
        SET {{dest}} LR14 ;;
    gc{{uid.n}}c:
{% endmacro %}

{% macro g_polo(dest) %}
        SET {{dest}} CR0 ;;
    {{inc_total(dest, rows_run)}}
        SUB {{dest}} {{dest}} LR1 ;;
{% for i in range(7) %}        ADD {{dest}} {{dest}} {{dest}} ;;
{% endfor %}
{% endmacro %}

{% macro generic_program() %}
        SET LR8 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
        SET LR5 CR0 ;;
    g3loopG:
{% for s3 in range(4) %}
{% set valid_s = (((s3 * L) % 16) <= 3) or (((s3 * L) % 16) >= 13) %}
{% set b0prev = ((s3 * L + L) // 128) - ((s3 * L) // 128) %}
{% if rem3 and s3 >= rem3 %}
        BEQ LR6 {{cr.packed2}}.H secskipG{{s3}} ;;
{% endif %}
        SET LR5 CR0 ;;
    g2loopG{{s3}}:
        SET LR1 CR0 ;;
    {{inc_total('LR1', rows_run)}}
    rowloopG{{s3}}:
        BEQ LR1 CR0 groupdoneG{{s3}} ;;
        SET LR12 CR0 ; SET LR13 CR0 ;;
        SET LR14 CR0 ;;
    {% set uid.n = uid.n + 1 %}
        BEQ LR6 CR0 gb1s{{uid.n}} ;;
        SET LR15 LR6 ;;
    gb1l{{uid.n}}:
    {{inc_total('LR14', rows_run)}}
        DEC LR15 1 ;;
        BLT.S CR0 LR15 gb1l{{uid.n}} ;;
    gb1s{{uid.n}}:
    {{inc_total('LR14', s3 * L // 128)}}
    {% set uid.n = uid.n + 1 %}
        BEQ LR5 CR0 gb2s{{uid.n}} ;;
        SET LR15 LR5 ;;
    gb2l{{uid.n}}:
    {{inc_total('LR14', 4 * stride0_1)}}
        DEC LR15 1 ;;
        BLT.S CR0 LR15 gb2l{{uid.n}} ;;
    gb2s{{uid.n}}:
    {% if valid_s %}
        SET LR10 LR14 ;;
    {{dec_total('LR10', stride0_1)}}
    {{inc_total('LR10', b0prev)}}
    {% else %}
        SET LR9 LR14 ;;
    {{dec_total('LR9', stride0_1)}}
    {{inc_total('LR9', b0prev)}}
    {% endif %}
    {{g_polo('LR14')}}
        SET LR2 LR14 ;;
    slotloopG{{s3}}:
        SET LR11 LR2 ;;
        INC LR11 128 ;;
        BLT.S CR0 LR11 slotsetupG{{s3}} ;;
        B rowstoreG{{s3}} ;;
    slotsetupG{{s3}}:
    {{g_clamp('LR11', 0)}}
    {{g_clamp('LR7', 128)}}
        SUB LR11 LR7 LR11 ;;
    {{g_clamp('LR7', 0)}}
        SET LR14 CR0 ;;
        INC LR14 128 ;;
        SET LR15 CR0 ;;
    {{g_div128('LR7', 'LR14', 'LR15')}}
        SET LR0 CR0 ;;
        ADD LR0 LR0 LR15 ;;
{% if not valid_s %}
        SET LR10 LR9 ;;
{% endif %}
    {{g_clamp('LR9', L + 128)}}
    {{inc_total('LR9', s3 * L)}}
        SET LR14 CR0 ;;
        INC LR14 128 ;;
        SET LR3 CR0 ;;
    {{g_div128('LR9', 'LR14', 'LR3')}}
    {{dec_total('LR3', (s3 * L) // 128)}}
    {{g_clamp('LR9', 0)}}
    {{inc_total('LR9', s3 * L)}}
        SET LR14 CR0 ;;
        INC LR14 128 ;;
        SET LR15 CR0 ;;
    {{g_div128('LR9', 'LR14', 'LR15')}}
    {{dec_total('LR15', (s3 * L) // 128)}}
{% if not valid_s %}
        SET LR14 LR9 ;;
{% endif %}
{% if valid_s %}
        ADD LR10 LR10 LR15 ;;
        SUB LR10 LR10 LR3 ;;
    {{inc_total('LR10', stride0_1)}}
{% else %}
        SET LR9 LR10 ;;
        ADD LR9 LR9 LR15 ;;
        SUB LR9 LR9 LR3 ;;
    {{inc_total('LR9', stride0_1)}}
        SET LR10 CR0 ;;
        ADD LR10 LR10 LR14 ;;
{% endif %}
{% if rem2 %}
    {% set uid.n = uid.n + 1 %}
        BEQ LR5 {{cr.packed2}}.L tailclG{{uid.n}} ;;
        B taildoneG{{uid.n}} ;;
    tailclG{{uid.n}}:
    {{g_polo('LR15')}}
        SUB LR15 LR15 LR2 ;;
        SET LR3 CR0 ;;
    {{inc_total('LR3', rem2 * L)}}
        SUB LR3 LR3 LR15 ;;
        BLT.S LR3 CR0 tailzeroG{{uid.n}} ;;
        BLT.S LR11 LR3 taildoneG{{uid.n}} ;;
        SET LR11 LR3 ;;
        B taildoneG{{uid.n}} ;;
    tailzeroG{{uid.n}}:
        SET LR11 CR0 ;;
    taildoneG{{uid.n}}:
{% endif %}
        SET LR3 CR0 ;;
        INC LR3 128 ;;
{% if valid_s %}
        SUB LR3 LR3 LR9 ;;
{% else %}
        SUB LR3 LR3 LR14 ;;
{% endif %}
        SET LR14 CR0 ;;
        INC LR14 128 ;;
        SUB LR7 LR14 LR7 ;;
        SUB LR14 LR14 LR7 ;;
{% if valid_s %}
        SUB LR9 LR9 LR14 ;;
        BLT.S LR9 CR0 shiftfixG{{s3}} ;;
        B shiftdoneG{{s3}} ;;
    shiftfixG{{s3}}:
    {{inc_total('LR9', 512)}}
    shiftdoneG{{s3}}:
{% endif %}
        ADDB LRD14 LR14 ;;
        BEQ LR11 CR0 slotdoneG{{s3}} ;;
{% if valid_s %}
        LD.MULT.CYCLIC LR10 {{cr.in0}} LR8 ;;
        LD.MULT R0 LR0 {{cr.in1}} ;;
{% else %}
        LD.MULT.CYCLIC LR0 {{cr.in1}} LR8 ;;
        LD.MULT R0 LR9 {{cr.in0}} ;;
{% endif %}
    elemG{{s3}}:
{% if valid_s %}
        MULT.RC.VV LR9 R0 0 LR8 {{cr.ds128}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD14 LRD12 7 ; DEC LR11 1 ;;
{% else %}
        MULT.RC.VE LR8 LR10 0 LR8 {{cr.ds128}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD14 LRD12 7 ; DEC LR11 1 ;;
{% endif %}
        DEC LR7 1 ; DEC LR3 1 ; ADDBI LRD14 1 ;;
{% if valid_s %}
        ADDBI LRD12 1 ; BEQ LR11 CR0 slotdoneG{{s3}} ;;
{% else %}
        ADDBI LRD12 1 ; INC LR10 1 ; BEQ LR11 CR0 slotdoneG{{s3}} ;;
{% endif %}
        BEQ LR7 CR0 bboundG{{s3}} ;;
    acheckG{{s3}}:
        BEQ LR3 CR0 aboundG{{s3}} ;;
        B elemG{{s3}} ;;
    bboundG{{s3}}:
{% if valid_s %}
        INC LR0 1 ; INC LR9 128 ;;
        LD.MULT R0 LR0 {{cr.in1}} ;;
{% else %}
        INC LR0 1 ;;
        LD.MULT.CYCLIC LR0 {{cr.in1}} LR8 ;;
{% endif %}
        SET LR14 CR0 ; SET LR15 CR0 ;;
        SET LR7 CR0 ;;
        INC LR7 128 ;;
        B acheckG{{s3}} ;;
    aboundG{{s3}}:
{% if valid_s %}
        INC LR10 1 ;;
        LD.MULT.CYCLIC LR10 {{cr.in0}} LR8 ;;
        SET LR14 CR0 ;;
        INC LR14 128 ;;
        SUB LR14 LR14 LR7 ;;
        SET LR9 CR0 ;;
        SUB LR9 LR9 LR14 ;;
{% else %}
        INC LR9 1 ; SET LR10 CR0 ;;
        LD.MULT R0 LR9 {{cr.in0}} ;;
{% endif %}
        SET LR3 CR0 ;;
        INC LR3 128 ;;
        B elemG{{s3}} ;;
    slotdoneG{{s3}}:
        BEQ LR3 CR0 slotincG{{s3}} ;;
        B slotdecG{{s3}} ;;
    slotincG{{s3}}:
{% if valid_s %}
        INC LR10 1 ;;
{% else %}
        INC LR9 1 ;;
{% endif %}
    slotdecG{{s3}}:
    {{dec_total('LR2', L)}}
        B slotloopG{{s3}} ;;
    rowstoreG{{s3}}:
        SET LR11 CR0 ;;
    {{inc_total('LR11', rows_run)}}
        SUB LR11 LR11 LR1 ;;
        SET LR14 LR11 ;;
    {{dec_total('LR14', rows_run - 1)}}
{% if rem2 %}
        BEQ LR5 {{cr.packed2}}.L tailstG{{s3}} ;;
{% endif %}
        BEQ LR14 CR0 lastfullG{{s3}} ;;
        B store128G{{s3}} ;;
{% if rem2 %}
    tailstG{{s3}}:
    {{dec_total('LR11', active_tail_rows - 1)}}
        BLT.S CR0 LR11 store0G{{s3}} ;;
        BEQ LR11 CR0 lasttailG{{s3}} ;;
        B store128G{{s3}} ;;
    store0G{{s3}}:
        ACTIVATE.QUANTIZE identity {{cr.ds0}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
        INC LR4 1 ; DEC LR1 1 ; B rowloopG{{s3}} ;;
    lasttailG{{s3}}:
        ACTIVATE.QUANTIZE identity {{cr.ds_last_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
        INC LR4 1 ; DEC LR1 1 ; B rowloopG{{s3}} ;;
{% endif %}
    lastfullG{{s3}}:
        ACTIVATE.QUANTIZE identity {{cr.ds_last_full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
        INC LR4 1 ; DEC LR1 1 ; B rowloopG{{s3}} ;;
    store128G{{s3}}:
        ACTIVATE.QUANTIZE identity {{cr.ds128}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
        INC LR4 1 ; DEC LR1 1 ; B rowloopG{{s3}} ;;
    groupdoneG{{s3}}:
        INC LR5 1 ;;
        BLT.S LR5 {{cr.limits}}.L g2loopG{{s3}} ;;
{% if rem3 and s3 >= rem3 %}
    secskipG{{s3}}:
{% endif %}
{% endfor %}
        INC LR6 1 ;;
        BLT.S LR6 {{cr.limits}}.H g3loopG ;;
        HALT ;;
{% endmacro %}

{% if generic_col %}{{generic_program()}}{% else %}
        SET LR8 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
        SET LR4 CR0 ; SET LR6 CR0 ; SET LR3 CR0 ;;
    g3loop:
{% for s3 in range(4) %}
    {{section(s3)}}
{% endfor %}
        INC LR1 {{rows_run}} ;;
        INC LR6 1 ;;
        BLT.S LR6 {{cr.limits}}.H g3loop ;;
        HALT ;;
{% endif %}
