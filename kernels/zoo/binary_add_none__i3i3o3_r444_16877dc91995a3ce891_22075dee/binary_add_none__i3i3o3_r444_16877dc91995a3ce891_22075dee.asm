{% macro start_row(ds) %}
LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1
{% endmacro %}
{% macro finish_row(ds) %}
MULT.VE LR2 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{% endmacro %}
{% macro plane_row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ start_row(ds) }} ;;
    {{ finish_row(ds) }} ; INC LR1 1 ;;
{% endmacro %}

    INC LR2 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 {{ cr.mixed }} loop ;;
plane:
    BEQ LR3 {{ cr.plane_last }} tail ;;
    {{ plane_row(cr.full) }}
    INC LR3 1 ; BEQ LR0 CR0 plane ;;
tail:
    {{ plane_row(cr.tail) }}
    SET LR3 CR0 ; BLT.S LR4 {{ cr.rows }} plane ;;
    HALT ;;

loop:
    {{ start_row(cr.full) }} ; BEQ LR1 {{ cr.rows }} last ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; {{ finish_row(cr.full) }} ; BEQ LR0 CR0 loop ;;
last:
    {{ finish_row(cr.full) }} ; HALT ;;
