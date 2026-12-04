{# Coefficients are constant across all spatial blocks of one channel. #}
{% macro affine(load_rem, load_bias, next, update, branch, early_update='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; {% if load_rem %}{{ load_rem }} ; {% endif %}{{ early_update }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; {% if load_bias %}{{ load_bias }} ; {% endif %}{{ update }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; {% if next %}{{ next }} ; {% endif %}{{ branch }} ;;
{% endmacro %}
{% set load = 'LD.MULT R0 LR11 ' ~ cr.in0 %}
{% set rem = 'LD.MULT.CYCLIC LR6 ' ~ cr.c2 ~ ' LR1' %}
{% set bias = 'LD.MULT.CYCLIC LR6 ' ~ cr.c1 ~ ' LR2' %}
{% set high = 'LD.MULT.CYCLIC LR6 ' ~ cr.c0 ~ ' LR0' %}
{% macro first_three() %}
    {{ affine(rem, bias, load, '', '') }}
    {% for i in range(2) %}
    {{ affine('', '', load, '', '') }}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR7 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; SET LR8 CR0 ;;
    INC LR8 4 ; SET LR6 CR0 ;;
    BNE {{ cr.blocks }} LR8 batch ;;
    {{ high }} ;;
    {{ load }} ; BEQ LR6 {{ cr.last_channel }} last_group ;;
stream:
    {{ first_three() }}
    {# The last spatial block consumes the old high coefficient before prefetching the next. #}
    {{ affine('', high, load, '', 'BLT.S LR6 ' ~ cr.last_channel ~ ' stream', 'INC LR6 1') }}
last_group:
    {{ first_three() }}
    {{ affine('', '', '', '', '') }}
    HALT ;;
batch:
    SET LR6 CR0 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR9 {{ cr.blocks }} ;;
    {{ load }} ; B generic ;;
tail:
    {{ affine('', '', '', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.in0_d2 ~ ' channel') }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.in0_d0 }} batch ;;
    HALT ;;
generic:
    {{ rem }} ;;
    {{ bias }} ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 tail ;;
generic_row:
    {{ affine('', '', load, 'DEC LR9 1', 'BLT.S CR0 LR9 generic_row') }}
    BEQ CR0 CR0 tail ;;
