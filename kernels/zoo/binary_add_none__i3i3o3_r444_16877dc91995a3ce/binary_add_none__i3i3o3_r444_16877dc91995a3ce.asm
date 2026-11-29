{% macro addrow(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    INC LR2 128 ;;
    BEQ {{ cr.tail }}.L {{ cr.full }}.L flat ;;
plane:
    SET LR5 CR0 ;;
    BLT.S LR5 {{ cr.last_block }} body ;;
    BEQ CR0 CR0 last ;;
body:
    {{ addrow(cr.full) }}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.last_block }} body ;;
last:
    {{ addrow(cr.tail) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes }} plane ;;
    HALT ;;
flat:
    {{ addrow(cr.full) }}
    BLT.S LR4 {{ cr.rows }} flat ;;
    HALT ;;
