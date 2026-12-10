{# Bias enters R_ACC via a unit multiply; the split scale retains affine precision. #}
{% macro affine(next_load, update, branch, store_ds) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ update }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.blocks }} ; {% if next_load %}{{ next_load }} ; {% endif %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; {{ branch }} ;;
{% endmacro %}
{% macro chunk(label, store_ds, branch) %}
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; SET LR10 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; SUB LR11 LR6 {{ cr.blocks }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ {{ cr.pixels_before_tail }} CR0 tail_{{ label }} ;;
pixel_{{ label }}:
    {{ affine('ADD LR10 LR10 ' ~ cr.blocks ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0, 'INC LR12 1', 'BLT.S LR12 ' ~ cr.pixels_before_tail ~ ' pixel_' ~ label, store_ds) }}
tail_{{ label }}:
    {{ affine('', 'INC LR6 1', branch, store_ds) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.scale_lo_slot }} ; SET LR2 {{ cr.bias_slot }} ;;
    SET LR6 CR0 ;;
{% if in0_d2 > 64 %}
    SET LR13 {{ cr.blocks }} ;;
    DEC LR13 1 ;;
chunk:
    {{ chunk('full', cr.active, 'BLT.S LR6 LR13 chunk') }}
{% endif %}
    {{ chunk('last', cr.tail, 'SET LR12 CR0') }}
    HALT ;;
