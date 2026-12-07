{% macro row(ds) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{% endmacro %}
{% if in0_d0 == 1 and in0_d1 <= 128 %}
    LD.MULT R0 LR0 {{ cr.coefficient }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {{ row(cr.ds_tail) }} ; HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR0 {{ cr.coefficient }} ;;
outer:
    SET LR2 CR0 ; BEQ {{ cr.full }} CR0 last ;;
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {{ row(cr.ds_full) }} ;;
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.full_last }} loop ;;
last:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {{ row(cr.ds_tail) }} ;;
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.row_last }} outer ;;
    HALT ;;
{% endif %}
