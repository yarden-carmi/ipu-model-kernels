{% macro product(index, ds) %}
    MULT.RC.VV {{ index }} R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; LD.MULT R0 LR15 {{ cr.in0 }} ; INC LR14 1 ; INC LR15 1 ;
{% endmacro %}
    LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
plain_loop:
    {{ product('LR0', cr.valid) | trim }} BLT.S LR15 {{ cr.last }} plain_loop ;;
    HALT ;;
