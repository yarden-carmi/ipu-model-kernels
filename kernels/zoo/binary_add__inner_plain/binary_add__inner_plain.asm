{# Gather each column directly into its output row. #}
{% macro group(label, count, mask, step) %}
    SET LR12 CR0 ; SET LR11 CR0 ; SET LR10 LR14 ;;
    SET LR7 CR0 ;;
{% if count > 1 %}
    INC LR7 {{ count - 1 }} ;;
{% endif %}
{{ label }}_column:
    SET LR4 LR10 ; SET LR5 CR0 ;;
    DEC LR5 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
{{ label }}_element:
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; LD.MULT R0 LR4 {{ cr.in1 }} ; INC LR5 1 ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR5 {{ cr.one }}.L ; ADD LR4 LR4 {{ cr.blocks }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR5 LR7 {{ label }}_element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR11 1 ;;
    INC LR13 1 ;;
    BLT.S LR11 LR9 {{ label }}_same ;;
    SET LR11 CR0 ; INC LR10 1 ;;
{{ label }}_same:
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.out0_d2 }} {{ label }}_column ;;
    ADD LR14 LR14 {{ step }} ;;
{% endmacro %}
    SET LR15 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
batch:
{% if out0_d1 // 128 > 0 %}
    SET LR8 CR0 ;;
full_group:
    {{ group('full', 128, 'CR15.L', cr.full_step) }}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.full_groups }} full_group ;;
{% endif %}
{% if out0_d1 % 128 %}
    {{ group('tail', out0_d1 % 128, cr.mask ~ '.L', cr.tail_step) }}
{% endif %}
    INC LR15 1 ;;
    BLT.S LR15 LR6 batch ;;
    HALT ;;
