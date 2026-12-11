{% set blocks = (in0_d1 + 127) // 128 %}
{% set height = (s0_numel // in0_d1) // in0_d3 %}
{% macro affine(next=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR14 1 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ;;
    MULT.VE LR4 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {% if next %}; LD.MULT R0 LR10 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR1 128 ; INC LR2 128 ;;
    INC LR2 128 ; INC LR3 192 ;;
    INC LR3 192 ;;
    INC LR4 128 ;;
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ; SET LR10 LR6 ; SET LR13 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
    LD.MULT R1 LR6 {{ cr.c4 }} ;;
yloop:
    SET LR11 LR13 ; SET LR14 CR0 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    INC LR10 {{ blocks }} ;;
{% if in0_d3 > 1 %}
xloop:
    {{ affine(true) }}
    INC LR11 {{ height * blocks }} ; INC LR10 {{ blocks }} ; BLT.S LR14 {{ cr.width_minus_one }} xloop ;;
{% endif %}
    {{ affine() }}
    INC LR13 {{ blocks }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.height }} yloop ;;
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.blocks }} chunk ;;
    HALT ;;
