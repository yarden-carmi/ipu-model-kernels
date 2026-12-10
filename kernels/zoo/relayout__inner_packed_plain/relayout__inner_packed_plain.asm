{# Identical packed layouts: preserve row boundaries and mask each group tail. #}
{% if in0_d2 % 2 == 0 and (2 * in0_d3) % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if in0_d0 * in0_d1 * (in0_d2 // 2) * ((in0_d3 * 2) // 128) > 1 %}
stream:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR2 {{ cr.copy_rows_last }} stream ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
{% else %}
{% macro group(mask, tag, final=false) %}
    SET LR3 CR0 ;;
{% set count = ((in0_d3 * (1 if final else 2)) + 127) // 128 %}
{% if count > 1 %}
full_{{ tag }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.final_count_last if final else cr.full_count_last }} full_{{ tag }} ;;
{% endif %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% if final and ((in0_d3 * 2 + 127) // 128) > count %}
    SET LR3 CR0 ;;
pad_{{ tag }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.padding_last }} pad_{{ tag }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
plane:
    SET LR4 CR0 ;;
{% if in0_d2 // 2 > 0 %}
group:
    {{ group(cr.regular_mask, 'regular') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.pairs_last }} group ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{ group(cr.final_mask, 'final', true) }}
{% endif %}
    INC LR2 1 ; BLT.S LR2 {{ cr.planes_last }} plane ;;
    HALT ;;
{% endif %}
