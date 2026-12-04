{% macro affine(load_scale, load_bias, next, update, branch, early='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 {% if load_scale %}; {{ load_scale }}{% endif %}{% if early %}; {{ early }}{% endif %} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 {% if load_bias %}; {{ load_bias }}{% endif %}{% if update %}; {{ update }}{% endif %} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 {% if next %}; {{ next }}{% endif %}{% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
{% set scale = 'LD.MULT.CYCLIC LR6 ' ~ cr.c2 ~ ' LR1' %}
{% set bias = 'LD.MULT.CYCLIC LR6 ' ~ cr.c1 ~ ' LR2' %}
{% set high = 'LD.MULT.CYCLIC LR6 ' ~ cr.c0 ~ ' LR0' %}
{% set input = 'LD.MULT R0 LR11 ' ~ cr.in0 %}
{% macro first_three() %}
    {{ affine(scale, bias, input, '', '') }}
    {% for i in range(2) %}
    {{ affine('', '', input, '', '') }}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR7 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; SET LR8 CR0 ;;
    INC LR8 4 ;;
    SET LR13 {{ cr.channels }} ;;
    DEC LR13 1 ;;
batch:
    SET LR6 CR0 ;;
channel:
    {{ high }} ; SET LR9 {{ cr.blocks }} ;;
    {{ input }} ; BNE LR9 LR8 generic ;;
    BEQ LR6 LR13 last_channel ;;
fast_channel:
    {{ first_three() }}
    {{ affine('', high, input, '', 'BLT.S LR6 LR13 fast_channel', 'INC LR6 1') }}
last_channel:
    {{ first_three() }}
tail:
    {{ affine('', '', '', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.channels ~ ' channel') }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.batches }} batch ;;
    HALT ;;
generic:
    {{ scale }} ;;
    {{ bias }} ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 tail ;;
generic_row:
    {{ affine('', '', input, 'DEC LR9 1', 'BLT.S CR0 LR9 generic_row') }}
    BEQ CR0 CR0 tail ;;
