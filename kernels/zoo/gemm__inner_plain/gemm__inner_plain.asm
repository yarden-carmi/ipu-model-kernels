{% set full = cr.masks ~ '.L' %}
{% set tail = cr.masks ~ '.H' %}
{% set sq = cr.scratch_qf ~ '.L' %}
{% set one = cr.scratch_qf ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set tiles = (s0_n + 127) // 128 %}
{% macro dot_chunk(label, count) %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 CR0 ;;
{% if count > 1 %}
    DEC LR3 1 ; SET LR14 CR0 ;; INC LR14 {{ count - 2 }} ;;
{{ label }}:
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% if count > 1 %} ; INC LR3 1 ; BLT.S LR3 LR14 {{ label }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR6 1 ; {% endif %}LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
    SET LR10 CR1 ; SET LR9 CR0 ;; INC LR9 128 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ; SET LR12 LR7 ;;
    SET LR15 CR1 ;;
tile:
    SET LR6 LR5 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; SET LR2 CR0 ; DEC LR6 1 ;;
{% if s0_k >= 128 %}
    INC LR2 {{ s0_k // 128 }} ;;
k_chunk:
    {{ dot_chunk('k_lane', 128) }}
    DEC LR2 1 ; BNE LR2 CR1 k_chunk ;;
{% endif %}
{% if s0_k % 128 %}
    {{ dot_chunk('k_tail', s0_k % 128) }}
{% endif %}
    {% if s0_bias %}MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; {% endif %}LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR7 1 ; INC LR15 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ sq }} {{ cr.tmp }} LR15 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;

{# Keep only the current residual row and the normalization intermediates. #}
    SET LR15 CR1 ;; INC LR15 1 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR9 ;;
{% for j in range(tiles) %}
{% set ds = tail if loop.last else full %}
    MULT.RC.VS LR9 0 LR0 {{ ds }} {{ sq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %} ; INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR9{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ one }} {{ sq }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR9 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR9 LR0 0 LR0 {{ full }} {{ sq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ sq }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ one }} {{ sq }} {{ cr.tmp }} LR0 ;;
    SET LR15 CR1 ; SET LR13 CR0 ;;
    INC LR15 1 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
{% for j in range(tiles) %}
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR9 ;;
    LD.MULT R0 LR13 {{ cr.gamma }} ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ sq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ sq }} {{ cr.tmp }} LR10 ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR9 ;;
    MULT.RC.VE LR9 LR9 0 LR0 {{ full }} {{ sq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
{% if not loop.last %}
    INC LR15 1 ; INC LR13 1 ; INC LR12 1 ;;
{% endif %}
{% endfor %}
    SET LR5 LR6 ;; INC LR5 1 ; BLT.S LR7 {{ cr.output_rows }} row ;;
    HALT ;;
