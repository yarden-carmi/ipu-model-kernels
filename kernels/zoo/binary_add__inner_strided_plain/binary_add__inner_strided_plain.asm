{% macro copy(c) %}
    SET LR1 LR7 ; SET LR6 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row{{ c }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; ADD LR1 LR1 {{ cr.nbatch }} ; INC LR6 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR6 {{ cr.rowlast }} row{{ c }} ;;
{% endmacro %}

    SET LR4 {{ cr.neg1 }} ; SET LR7 CR0 ;;
outer:
{% for c in range(out0_d1 // in0_d1) %}{{ copy(c) }}{% endfor %}
    INC LR7 1 ; BLT.S LR7 {{ cr.nbatch_m1 }} outer ;;
    HALT ;;
