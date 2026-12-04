{# The transpose view maps each channel to consecutive spatial rows. #}
{% set load = 'LD.MULT R0 LR10 ' ~ cr.in0 %}
{% set high = 'LD.MULT.CYCLIC LR6 ' ~ cr.c0 ~ ' LR0' %}
{% set rem = 'LD.MULT.CYCLIC LR6 ' ~ cr.c2 ~ ' LR1' %}
{% set bias = 'LD.MULT.CYCLIC LR6 ' ~ cr.c1 ~ ' LR2' %}
{% macro affine(first, second, next, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR11 LR10 {% if first %}; {{ first }} {% endif %};;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 {% if second %}; {{ second }} {% endif %};;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {% if next %}; {{ next }} {% endif %}{% if update %}; {{ update }} {% endif %}{% if branch %}; {{ branch }} {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR6 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR8 CR0 ;;
    INC LR8 4 ;;
    BNE LR8 {{ cr.blocks }} channel ;;
    {{ high }} ;;
    {{ load }} ; BEQ LR6 {{ cr.last_group }} last ;;
{% macro first_three() %}
    {{ affine(rem, bias, load, '', '') }}
    {% for i in range(2) %}
    {{ affine('', '', load, '', '') }}
    {% endfor %}
{% endmacro %}
stream:
    {{ first_three() }}
    {{ affine('INC LR6 1', high, load, '', 'BLT.S LR6 ' ~ cr.last_group ~ ' stream') }}
last:
    {{ first_three() }}
    {{ affine('', '', '', '', '') }}
    HALT ;;
channel:
    {{ high }} ; SET LR9 {{ cr.blocks }} ;;
    {{ rem }} ; DEC LR9 1 ;;
    {{ bias }} ;;
    {{ load }} ; BEQ LR9 CR0 tail ;;
spatial:
    {{ affine('DEC LR9 1', '', load, '', 'BLT.S CR0 LR9 spatial') }}
tail:
    {{ affine('INC LR6 1', '', '', '', 'BLT.S LR6 ' ~ cr.pixels ~ ' channel') }}
    HALT ;;
