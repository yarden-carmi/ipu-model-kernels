{% set ds = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro vec(qf, first=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qf }} ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro mac(lane) %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD
{%- endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR7 CR0 ;;
    SET LR10 {{ cr.s0_m }} ; SET LR12 CR0 ; SET LR13 {{ cr.last_lane }} ;;
    DEC LR12 1 ; DEC LR8 1 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    LD.MULT R0 LR4 {{ cr.w }} ; SET LR6 LR8 ;;
    {{ vec(qi, true) }} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{# Keep the single-word lane loop; use its final MAC to load the next input. #}
{% for j in range(s0_k // 128) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR3 LR12 ;;
lane_{{ j }}:
    {{ mac('LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.lane_end }} lane_{{ j }} ;;
    {{ mac('LR13') }} ; {% if loop.last %}LD.MULT R0 LR7 {{ cr.in1 }}{% else %}INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
    {{ vec(cr.qf_in1 ~ '.L') }} ; LD.MULT R0 LR7 {{ cr.addend }} ; SET LR5 LR7 ;;
    {{ vec(cr.qf_addend ~ '.L') }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR7 1 ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    SET LR8 LR6 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
