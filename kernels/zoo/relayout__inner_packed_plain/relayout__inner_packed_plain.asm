{% set pack = [[1,128 // in0_d3] | max, 2 + 126 * ([1,7 // in0_d3] | min)] | min %}
{% macro group(tag, last) %}
{% if pack * in0_d3 > 128 %}
    SET LR5 CR0 ;;
{{ tag }}_rows:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR1 1 ; INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR5 {{ cr.group_rows }} {{ tag }}_rows ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_tail if last else cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; DEC LR2 1 ;;
{% if in0_d2 % pack == 0 and (pack * in0_d3) % 128 == 0 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR1 {{ cr.total }} copy ;;
{% else %}
plane:
{% if in0_d2 // pack > 0 %}
    SET LR4 CR0 ;;
group:
    {{ group('full', false) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.full_groups }} group ;;
{% endif %}
{% if in0_d2 % pack %}
    {{ group('last', true) }}
{% endif %}
    DEC LR13 1 ; BNE LR13 CR1 plane ;;
{% endif %}
    HALT ;;
