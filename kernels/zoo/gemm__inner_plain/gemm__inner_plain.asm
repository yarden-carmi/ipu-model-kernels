{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD{% endmacro %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro dot_chunk(label, count, end, resident=false) %}
{% if not resident %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    SET LR3 LR15 ; {{ load_weight() }} ; INC LR2 1 ;;
{% endif %}
{% if count > 1 %}
{{ label }}:
    {{ mac() }} ; {{ load_weight() }} ; INC LR3 1 ; BLT.S LR3 {{ end }} {{ label }} ;;
{% endif %}
    {{ mac() }} ; INC LR3 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
row:
    LD.MULT R1 LR8 {{ cr.in0 }} ; SET LR4 LR15 ; SET LR6 {{ cr.tiles }} ;;
tile:
    {{ load_weight() }} ; SET LR2 LR8 ; SET LR9 LR13 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; {{ load_weight() }} ; INC LR2 1 ; SET LR3 CR0 ;;
    INC LR3 127 ;;
    {# Keep the first input chunk in R1 across all output-channel tiles. #}
    {{ dot_chunk('resident_lane', [s0_k, 128] | min, cr.resident_end, true) }} ;;
{% if s0_k >= 256 %}
chunk:
    {{ dot_chunk('lane', 128, cr.lane_end) }} ; DEC LR9 1 ; BNE LR9 CR1 chunk ;;
{% endif %}
{% if s0_k > 128 and s0_k % 128 %}
    {{ dot_chunk('tail_lane', s0_k % 128, 'LR12') }} ;;
{% endif %}
    LD.MULT R0 LR5 {{ cr.in1 }} ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.addend }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_addend }}.L ; ACC.ADD ; BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR8 LR2 ; INC LR10 1 ; BLT.S LR10 LR14 row ;;
    HALT ;;
