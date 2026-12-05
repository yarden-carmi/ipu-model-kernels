{# Spatial rows are already in output order through the input view. #}
{% macro affine(lo='', bias='', next='', update='', branch='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; {{ lo }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; {% if bias %}{{ bias }} ; {% endif %}{{ update }} ;;
    MULT.RC.VV LR2 R1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; {% if next %}{{ next }} ; {% endif %}{{ branch }} ;;
{% endmacro %}
{% set lo = 'LD.MULT.CYCLIC LR6 ' ~ cr.c2 ~ ' LR1' %}
{% set bias = 'LD.MULT.CYCLIC LR6 ' ~ cr.c1 ~ ' LR2' %}
{% set next_input = 'LD.MULT R0 LR11 ' ~ cr.in0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR7 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    INC LR8 4 ;;
batch:
    SET LR6 CR0 ; LD.MULT R1 LR5 {{ cr.c3 }} ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR9 {{ cr.blocks }} ;;
    {{ next_input }} ; BNE LR9 LR8 generic ;;
    {{ affine(lo, bias, next_input) }}
    {% for i in range(2) %}
    {{ affine(next=next_input) }}
    {% endfor %}
tail:
    {{ affine(next='LD.MULT R1 LR6 ' ~ cr.c3, update='INC LR6 1', branch='BLT.S LR6 ' ~ cr.channels ~ ' channel') }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.batches }} batch ;;
    HALT ;;
generic:
    {{ lo }} ;;
    {{ bias }} ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 tail ;;
generic_row:
    {{ affine(next=next_input, update='DEC LR9 1', branch='BLT.S CR0 LR9 generic_row') }}
    BEQ CR0 CR0 tail ;;
