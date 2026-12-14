{# Row-wise multiply reading in0/in1 in lanes=3 layout (pack 1 or 4) and
   writing out0 in lanes=3, pack=2. Regime A (pack_in0==1) loops over output
   row groups (2 heights each); regime B (pack_in0==4, in0_d3==14) loops over
   input groups (4 heights -> 2 output groups). broadcast=col multiplies by
   the scalar in lane 0 of the channel's in1 row; broadcast=none multiplies
   two rows vector-wise. Slot pieces are gathered into ACC with ACC.RESHAPE. #}
{% set L = in0_d3 %}
{% set dL = L - 14 %}{% set adL = dL if dL >= 0 else -dL %}
{% set P0 = 1 + 3 * (1 if adL == 0 else 0) %}
{% set Li = in1_d3 %}
{% set dLi = Li - 14 %}{% set adLi = dLi if dLi >= 0 else -dLi %}
{% set P1 = 1 + 3 * (1 if adLi == 0 else 0) %}
{% set rpg0 = (L * P0 + 127) // 128 %}
{% set rpg1 = (Li * P1 + 127) // 128 %}
{% set rows_out = (2 * L + 127) // 128 %}
{% set tail_exists = (in0_d2 % 2 == 1) if P0 == 1 else (in0_d2 % 4 != 0) %}
{% macro multop() %}{% if broadcast == 'col' %}MULT.RC.VE LR0 LR0 0 LR0 {{cr.ds_a}}.L {{cr.qf_in0}}.L{% else %}MULT.RC.VV LR0 R0 0 LR0 {{cr.ds_a}}.L {{cr.qf_in0}}.L{% endif %}{% endmacro %}
{% macro incs(reg, n) %}{% for i in range(n) %}INC {{reg}} 1 ; {% endfor %}{% endmacro %}
{% macro incwords(reg, n) %}{% for i in range(n) %}INC {{reg}} 1 ;;
{% endfor %}{% endmacro %}
{% macro idxsetup(simm, dimm) %}
    SET LR14 {{cr.indices_lo}} ; SET LR15 {{cr.indices_hi}} ; SET LR12 {{cr.indices_lo}} ;;
    SET LR13 {{cr.indices_hi}} ; ADDBI LRD14 {{simm}} ;;
    ADDBI LRD12 {{dimm}} ;;
{% endmacro %}
{% macro reshape_chunks(src_lane, dst_lane, length) %}
    {{idxsetup(src_lane, dst_lane)}}
{% set full8 = length // 8 %}{% set rem = length % 8 %}
{% for c in range(full8) %}
    {{multop()}} ; ACC.RESHAPE LRD14 LRD12 0{% if c %} ; ADDBI LRD14 8 ; ADDBI LRD12 8{% endif %} ;;
{% endfor %}
{% if rem %}
    {{idxsetup((src_lane + 8 * full8 - (8 - rem)) % 256, (dst_lane + 8 * full8 - (8 - rem)) % 256)}}
    {{multop()}} ; ACC.RESHAPE LRD14 LRD12 {{8 - rem}} ;;
{% endif %}
{% endmacro %}
{% macro act(r, tail) %}
{% if tail %}
{% if r == 0 %}    ACTIVATE.QUANTIZE identity {{cr.ds_c}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% elif r == 1 %}    ACTIVATE.QUANTIZE identity {{cr.ds_d}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% elif r == 2 %}    ACTIVATE.QUANTIZE identity {{cr.ds_d}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% else %}    ACTIVATE.QUANTIZE identity {{cr.ds_e}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% endif %}
{% else %}
{% if r == 0 %}    ACTIVATE.QUANTIZE identity {{cr.ds_a}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% elif r == 1 %}    ACTIVATE.QUANTIZE identity {{cr.ds_b}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% elif r == 2 %}    ACTIVATE.QUANTIZE identity {{cr.ds_b}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% else %}    ACTIVATE.QUANTIZE identity {{cr.ds_c}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro pieceA(s, ro, src_lane, dst_lane, length) %}
{% if broadcast == 'col' %}
    SET LR6 LR2 ;;
    {{incwords('LR6', s * rpg0 + ro)}}    LD.MULT.CYCLIC LR6 {{cr.in0}} LR0 ;;
{% else %}
    SET LR6 LR2 ;;
    {{incwords('LR6', s * rpg0 + ro)}}    SET LR8 LR3 ;;
    {{incwords('LR8', s * rpg1 + ro)}}    LD.MULT R0 LR8 {{cr.in1}} ;;
    LD.MULT.CYCLIC LR6 {{cr.in0}} LR0 ;;
{% endif %}
    {{reshape_chunks(src_lane, dst_lane, length)}}
{% endmacro %}
{% macro bodyA(full) %}
{% for r in range(rows_out) %}
{% for s in [0, 1] %}
{% if full or s == 0 %}
{% set wlo = s * L if s * L > r * 128 else r * 128 %}
{% set whi = (s + 1) * L if (s + 1) * L < (r + 1) * 128 else (r + 1) * 128 %}
{% if whi > wlo %}
{% set ws_lo = wlo - s * L %}{% set ws_hi = whi - s * L %}{% set dst0 = wlo - r * 128 %}
{% for ro in range(rpg0) %}
{% set seg_lo = ws_lo if ws_lo > ro * 128 else ro * 128 %}
{% set seg_hi = ws_hi if ws_hi < (ro + 1) * 128 else (ro + 1) * 128 %}
{% if seg_hi > seg_lo %}
    {{pieceA(s, ro, seg_lo - ro * 128, dst0 + seg_lo - ws_lo, seg_hi - seg_lo)}}
{% endif %}
{% endfor %}
{% endif %}
{% endif %}
{% endfor %}
{{act(r, not full)}}
{% endfor %}
{% endmacro %}
{% macro loadB() %}
{% if broadcast == 'col' %}
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
{% else %}
    LD.MULT R0 LR2 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR3 {{cr.in1}} LR0 ;;
{% endif %}
{% endmacro %}
{% macro advB() %}
    INC LR2 1 ; {% if broadcast != 'col' %}INC LR3 1 ; {% endif %}NOP ;;
{% endmacro %}
{% macro bodyBfull() %}
    {{loadB()}}
    {{multop()}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.ds_a}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
    {{reshape_chunks(28, 0, 28)}}
    ACTIVATE.QUANTIZE identity {{cr.ds_a}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% endmacro %}
{% macro bodyBtail() %}
{% set remh = in0_d2 % 4 %}
    {{loadB()}}
{% if remh == 1 %}
    {{multop()}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.ds_c}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% elif remh == 2 %}
    {{multop()}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.ds_a}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% else %}
    {{multop()}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.ds_a}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
    {{reshape_chunks(28, 0, 14)}}
    ACTIVATE.QUANTIZE identity {{cr.ds_c}}.H {{cr.qf_out0}}.L {{cr.out0}} LR1 ;; INC LR1 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ;;
blk_loop:
{% if broadcast == 'col' %}
    LD.MULT R0 LR7 {{cr.in1}} ;;
    INC LR7 1 ;;
{% endif %}
    SET LR5 CR0 ;;
og_loop:
    INC LR5 1 ;;
{% if tail_exists %}
    BEQ LR5 {{cr.group_limit}} tail_grp ;;
{% endif %}
{% if P0 == 1 %}
    {{bodyA(true)}}
    {{incwords('LR2', 2 * rpg0)}}{% if broadcast != 'col' %}{{incwords('LR3', 2 * rpg1)}}{% endif %}{% else %}
    {{bodyBfull()}}
    {{advB()}}
{% endif %}
    BGE.S LR5 {{cr.group_limit}} blk_end ;;
    B og_loop ;;
tail_grp:
{% if P0 == 1 %}
    {{bodyA(false)}}
    {{incwords('LR2', rpg0)}}{% if broadcast != 'col' %}{{incwords('LR3', rpg1)}}{% endif %}
{% else %}
    {{bodyBtail()}}
    {{advB()}}
{% endif %}
blk_end:
    INC LR4 1 ;;
    BLT.S LR4 {{cr.blocks_total}} blk_loop ;;
    HALT ;;
