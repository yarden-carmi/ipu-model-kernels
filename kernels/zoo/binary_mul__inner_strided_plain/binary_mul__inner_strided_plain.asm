{% macro affine(next_load, update, branch, precise, ds) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ update }} ;;
    {% if precise %}MULT.RC.VV LR1 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;{% endif %}
    MULT.RC.VE LR2 CR1 0 LR0 {{ ds }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.blocks }} ; {% if next_load %}{{ next_load }} ; {% endif %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; {{ branch }} ;;
{% endmacro %}
{% macro body(label, precise, ds, next_block) %}
{{ label }}:
    LD.MULT.CYCLIC LR6 {{ cr.c0 if precise else cr.c3 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; SET LR10 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; SUB LR11 LR6 {{ cr.blocks }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ LR14 CR0 {{ label }}_tail ;;
{{ label }}_pixel:
    {{ affine('ADD LR10 LR10 ' ~ cr.blocks ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0, 'INC LR12 1', 'BLT.S LR12 LR14 ' ~ label ~ '_pixel', precise, ds) }}
{{ label }}_tail:
    {{ affine('', 'INC LR6 1', next_block, precise, ds) }}
{% endmacro %}
{% macro pass(label, precise) %}
{{ label }}:
    BEQ LR13 CR0 {{ label }}_last ;;
    {{ body(label ~ '_full', precise, cr.active, 'BLT.S LR6 LR13 ' ~ label ~ '_full') }}
    {{ body(label ~ '_last', precise, cr.last_active, '') }}
    HALT ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR14 {{ cr.pixels }} ; SET LR13 {{ cr.blocks }} ;;
    INC LR1 128 ; INC LR2 128 ; DEC LR14 1 ;;
    INC LR2 128 ; DEC LR13 1 ; BEQ {{ cr.qf_in0 }}.L {{ cr.qf_out0 }}.L precise ;;
    {{ pass('fast', false) }}
    {{ pass('precise', true) }}
