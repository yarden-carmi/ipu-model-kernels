{# Bias enters R_ACC via a unit multiply; the split scale retains affine precision. #}
{% macro affine(next_load, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ update }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.blocks }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; {% if next_load %}{{ next_load }} ; {% endif %} ;;
    MULT.VE LR4 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR14 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; INC LR14 {{ in0_d2 }} ;;
    INC LR4 128 ;;
    INC LR1 128 ; INC LR2 128 ; DEC LR14 1 ;;
    INC LR2 128 ; INC LR3 128 ; SET LR7 {{ cr.blocks }} ;;
    DEC LR7 1 ; INC LR3 128 ;;
    INC LR3 128 ;;
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR13 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; SET LR9 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; SUB LR11 LR6 {{ cr.blocks }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
    LD.MULT R1 LR6 {{ cr.c4 }} ;;
column:
    SET LR12 CR0 ; SET LR10 LR9 ; ADD LR9 LR9 {{ cr.blocks }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} {% if in0_d2 > 33 %}; BEQ LR14 CR0 tail{% endif %} ;;
{% if in0_d2 <= 33 %}
{% for i in range(in0_d2 - 1) %}
    {{ affine('ADD LR10 LR10 ' ~ cr.step ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0, 'INC LR12 1', '') }}
{% endfor %}
{% else %}
pixel:
    {{ affine('ADD LR10 LR10 ' ~ cr.step ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0, 'INC LR12 1', 'BLT.S LR12 LR14 pixel') }}
tail:
{% endif %}
    {{ affine('', 'INC LR13 1', 'BLT.S LR13 ' ~ cr.width ~ ' column') }}
    INC LR6 1 ; BLT.S LR6 LR7 chunk ;;
    HALT ;;
