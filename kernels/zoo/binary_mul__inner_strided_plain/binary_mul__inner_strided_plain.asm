{# out[b,h,s,z] = in0stored[b,s,h*D+z] * in1[b,z], D=out0_d3<=128.
   Layouts: in0 lanes=2 rows[b,s]; in1/out lanes=3.
   Runtime loops: b (LR4), s (LR5). Heads h unrolled (<=32): segment h lies in
   in0 row (h*D)//128 at lane shift (h*D)%128, read via MULT.RC rc_idx=LR6.
   Invariant at a MULT word: LR3 = out_row-1 (its INC makes the store row),
   LR6 = 0 (its INC adds the shift), cyclic slot holds the segment's in0 row,
   R0 holds in1[b]. Next segment's in0 row is prefetched in this word. #}
{% set H = out0_d1 %}{% set D = out0_d3 %}{% set S = out0_d2 %}
{% macro trans_next() %}
    {% if H > 1 %}SUB LR3 LR3 {{ cr.out_s_abs }} ; {% endif %}ADD LR1 LR1 {{ cr.in0_s_delta }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR6 CR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SUB LR3 LR3 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
sloop:
{% for h in range(H) %}
{% set r = (h * D) // 128 %}{% set shift = (h * D) % 128 %}
{% set prev_shift = ((h - 1) * D) % 128 if h > 0 else 0 %}{% set dshift = shift - prev_shift %}
    {% if dshift > 0 %}INC LR6 {{ dshift }} ; {% elif dshift < 0 %}DEC LR6 {{ -dshift }} ; {% endif %}MULT.RC.VV LR6 R0 0 LR0 {{ cr.dsD }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsD }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1{% if h < H - 1 %}{% if ((h + 1) * D) // 128 != r %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %}{% else %} ; INC LR5 1 ; BLT.S LR5 {{ cr.slimit }} nexts{% endif %} ;;
{% endfor %}
    INC LR4 1 ; BLT.S LR4 {{ cr.blimit }} nextb ;;
    HALT ;;
nexts:
    {{ trans_next() }}
    B sloop ;;
nextb:
    ADD LR1 LR1 {{ cr.in0_s_delta }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR6 CR0 ;;
{% if in1_d0 > 1 %}
    ADD LR2 LR2 {{ cr.in1_bstep }} ; LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR5 CR0 ;;
{% else %}
    SET LR5 CR0 ;;
{% endif %}
    B sloop ;;
