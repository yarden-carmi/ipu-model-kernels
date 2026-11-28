{% macro add_row(i) %}
    MULT.VE LR{{ 5 + i }} CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR4 LR1 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR6 32 ; INC LR7 64 ; INC LR8 96 ;;
loop:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    INC LR3 1 ;;
{% for i in range(4) %}
    {{ add_row(i) }}
{% endfor %}
    BLT.S LR3 {{ cr.packed_rows }} loop ;;
    HALT ;;
