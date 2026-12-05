{# A single scale suffices for e1 stores; retain split-scale precision for e2. #}
{% macro affine(split, next_load, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ update }} ;;
    {% if split %}
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    {% endif %}
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.blocks }} ; {% if next_load %}{{ next_load }} ; {% endif %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; {{ branch }} ;;
{% endmacro %}
{% macro chunks(label, split, scale) %}
{{ label }}:
    LD.MULT.CYCLIC LR6 {{ scale }} LR0 ; SET LR12 CR0 ;;
    {% if split %}
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; SET LR10 LR6 ;;
    {% endif %}
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; SUB LR11 LR6 {{ cr.blocks }} ;;
    LD.MULT R0 {{ 'LR10' if split else 'LR6' }} {{ cr.in0 }} ; {% if not split %}SET LR10 LR6 ; {% endif %}BEQ LR14 CR0 {{ label }}_tail ;;
{{ label }}_pixel:
    {{ affine(split, 'ADD LR10 LR10 ' ~ cr.blocks ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0, 'INC LR12 1', 'BLT.S LR12 LR14 ' ~ label ~ '_pixel') }}
{{ label }}_tail:
    {{ affine(split, '', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.blocks ~ ' ' ~ label) }}
    HALT ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR14 {{ cr.pixels }} ;;
    INC LR1 128 ; INC LR2 128 ; DEC LR14 1 ;;
    INC LR2 128 ; BNE {{ cr.qf_out0 }}.L {{ cr.qf_c1 }}.L split_scale ;;
    {{ chunks('single_scale', false, cr.c3) }}
    {{ chunks('split_scale', true, cr.c0) }}
