{% set vector_sum = act_out0 == 'relu' and out0_d3 > 8 %}
{% if vector_sum %}
    {# Add in the native channel lanes before transposing. For short output
       rows, gather both operands directly to avoid intermediate rounding. #}
    SET LR8 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
{% macro sum_row(next_row) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.gather }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.gather }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ cr.gather }}.L {{ cr.gather }}.H {{ cr.sums }} LR8 {% if next_row %}; LD.MULT R0 LR13 {{ cr.in0 }} ; INC LR13 1 ; BLT.S LR8 LR11 sum_rows{% endif %} ;;
{% endmacro %}
{% if in0_d0 * in0_d2 * in0_d3 * ((in0_d1 + 127) // 128) > 1 %}
sum_rows:
    {{ sum_row(true) }}
{% endif %}
    {{ sum_row(false) }}
{% endif %}
    {# Traverse output rows in batch/channel/height order. #}
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
batch:
    SET LR7 CR0 ; SET LR1 CR0 ;;
channel:
    SET LR9 CR0 ; SET LR3 LR2 ;;
height:
    SET LR12 LR3 ; SET LR14 CR0 ;;
    DEC LR14 1 ; LD.MULT R0 LR12 {% if vector_sum %}{{ cr.sums }}{% else %}{{ cr.in0 }}{% endif %} ;;
{% macro gather_lane(prefetch) %}
{% if vector_sum %}
    MULT.EE LR1 CR1 0 LR0 {{ cr.gather }}.L {{ cr.gather }}.H ; AGG.SUM.FIRST LR14 {{ cr.masks }}.L ; INC LR14 1 {% if prefetch %}; LD.MULT R0 LR12 {{ cr.sums }} ; ADD LR12 LR12 {{ cr.step }} ; BLT.S LR14 {{ cr.last_lane }}.H width{% endif %} ;;
{% else %}
    MULT.EE LR1 CR1 0 LR0 {{ cr.gather }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.masks }}.L ; LD.MULT R0 LR12 {{ cr.in1 }} ; INC LR14 1 ;;
    MULT.EE LR1 CR1 0 LR0 {{ cr.gather }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR14 {{ cr.masks }}.L {% if prefetch %}; LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.step }} ; BLT.S LR14 {{ cr.last_lane }}.H width{% endif %} ;;
{% endif %}
{% endmacro %}
{% if out0_d3 > 1 %}
width:
    {{ gather_lane(true) }}
{% endif %}
    {{ gather_lane(false) }}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR9 1 ; ADD LR3 LR3 {{ cr.row_step }} ; BLT.S LR9 {{ cr.height }} height ;;
    INC LR7 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.last_lane }}.L no_wrap ;;
    SET LR1 CR0 ; INC LR2 1 ;;
no_wrap:
    BLT.S LR7 {{ cr.cb }}.L channel ;;
    ADD LR2 LR2 LR10 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.cb }}.H batch ;;
    HALT ;;
