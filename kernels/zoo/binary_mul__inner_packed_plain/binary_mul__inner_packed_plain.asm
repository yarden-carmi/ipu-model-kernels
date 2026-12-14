{# Bias enters R_ACC via a unit multiply; the split scale retains affine precision. #}
{% set height_runs = in0_d0 * in0_d2 %}
{% set next_input = 'ADD LR10 LR10 ' ~ cr.blocks ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0 %}
{% macro affine(next_load='', update='', branch='', first=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% if first %} ; LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3{% endif %} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if update %} ; {{ update }}{% endif %} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.blocks }} ; {% if next_load %}{{ next_load }}{% endif %} ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c3 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11{% if branch %} ; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
    INC LR1 128 ; INC LR2 128 ;;
    INC LR2 128 ; INC LR3 192 ;;
    INC LR3 192 ;;
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; SET LR10 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; SUB LR11 LR6 {{ cr.blocks }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% if height_runs <= 32 %}
{% for i in range(height_runs) %}
{% if loop.last %}
    {{ affine('', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.blocks ~ ' chunk', loop.first) }}
{% else %}
    {{ affine(next_input, first=loop.first) }}
{% endif %}
{% endfor %}
{% else %}
    {{ affine(next_input, 'INC LR12 1', first=true) }}
pixel:
    {{ affine(next_input, 'INC LR12 1', 'BLT.S LR12 ' ~ cr.penultimate ~ ' pixel') }}
    {{ affine('', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.blocks ~ ' chunk') }}
{% endif %}
    HALT ;;
