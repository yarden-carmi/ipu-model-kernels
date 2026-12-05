    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR14 CR0 ;;
    DEC LR15 1 ; INC LR14 128 ;;
row:
    SET LR3 CR0 ; SET LR4 CR0 ;;
channel:
    LD.MULT R0 LR0 {{ cr.w }} ; SET LR5 LR1 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR14 ; INC LR4 1 ;;
    MULT.RC.VE LR14 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
block:
    SET LR7 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    DEC LR7 1 ;;
{% macro mac() %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR7 1 ;;
{% endmacro %}
{% for i in range(32) %}
    {{ mac() }}{{ mac() }}{{ mac() }}{{ mac() }}
{% endfor %}
    INC LR5 1 ; INC LR6 1 ; DEC LR4 1 ; BEQ LR6 {{ cr.lastblock }} block_done ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; B block ;;
block_done:
    BEQ LR3 {{ cr.lastchunk }} last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; INC LR15 1 ; INC LR3 1 ; B channel ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; INC LR15 1 ; ADD LR1 LR1 {{ cr.kblocks }} ; INC LR2 1 ; BLT.S LR2 {{ cr.lastrow }} row ;;
    HALT ;;
