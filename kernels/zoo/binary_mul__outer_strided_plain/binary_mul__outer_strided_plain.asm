{% macro affine(first_load, second_load, third_load, update='', branch='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; {{ first_load }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 {% if second_load %}; {{ second_load }}{% endif %}{% if update %}; {{ update }}{% endif %} ;;
    MULT.RC.VV LR2 R1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 {% if third_load %}; {{ third_load }}{% endif %}{% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
{% set load_input = 'LD.MULT R0 LR11 ' ~ cr.in0 %}
{% set load_high = 'LD.MULT.CYCLIC LR6 ' ~ cr.c0 ~ ' LR0' %}
{% set load_low = 'LD.MULT.CYCLIC LR6 ' ~ cr.c2 ~ ' LR1' %}
{% set load_bias = 'LD.MULT.CYCLIC LR6 ' ~ cr.c1 ~ ' LR2' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR10 CR0 ;;
    INC LR2 128 ; SET LR6 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; SET LR7 CR0 ; {{ load_high }} ;;
channel:
    LD.MULT R1 LR6 {{ cr.c3 }} ; SET LR9 {{ cr.blocks }} ;;
    {{ load_input }} ;;
{% if in0_d1 == 512 %}
    {{ affine(load_low, load_bias, load_input) }}
    {% for i in range(2) %}
    {{ affine('', '', load_input) }}
    {% endfor %}
{% else %}
    {{ load_low }} ; DEC LR9 1 ;;
    {{ load_bias }} ; BEQ LR9 CR0 tail ;;
row:
    {{ affine('', '', load_input, 'DEC LR9 1', 'BLT.S CR0 LR9 row') }}
{% endif %}
tail:
    {{ affine('', '', load_high, 'INC LR6 1', 'BLT.S LR6 ' ~ cr.channels ~ ' channel') }}
    INC LR7 1 ; SET LR6 CR0 ;;
    {{ load_high }} ; BLT.S LR7 {{ cr.batches }} channel ;;
    HALT ;;
