{% macro product(tail) %}
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR4 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.spec }}.{{ 'H' if tail else 'L' }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.{{ 'H' if tail else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SUB LR2 LR2 CR1 ;;
outer:
    SET LR3 CR0 ;;
{% if (in0_d1 + 127) // 128 <= 32 %}
{% for b in range((in0_d1 + 127) // 128) %}
    {{ product(b == (in0_d1 + 127) // 128 - 1) }}
{% endfor %}
    BLT.S LR1 {{ cr.limit }} outer ;;
    HALT ;;
{% else %}
block:
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR4 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
    INC LR1 1 ; BLT.S LR3 {{ cr.block_limit }} full ;;
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.spec }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    BLT.S LR1 {{ cr.limit }} outer ;;
    HALT ;;
full:
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR3 {{ cr.block_limit }} block ;;
    HALT ;;
{% endif %}
