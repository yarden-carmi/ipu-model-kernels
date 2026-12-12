{# Stream rows of B, selecting each scalar from the current A row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    INC LR15 127 ; SET LR14 CR0 ;;
    INC LR14 64 ;;
head:
    SET LR5 CR0 ;;
row:
    SET LR6 CR0 ;;
tile:
    SET LR8 LR1 ; ADD LR9 LR2 LR6 ; SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR11 {{ cr.k }} ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
reduce:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; DEC LR11 1 ;;
{% if n == 64 %}
{% if k % 2 %}
    BEQ LR11 CR0 finish ;;
{% endif %}
    MULT.RC.VE LR14 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; DEC LR11 1 ; INC LR9 1 ;;
{% else %}
    ADD LR9 LR9 {{ cr.ntiles }} ;;
{% endif %}
    BEQ LR11 CR0 finish ;;
    BLT.S LR10 LR15 reduce ;;
    SET LR10 CR0 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    DEC LR10 1 ; B reduce ;;
finish:
{% if n % 128 %}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.ntiles }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; B row_done ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR6 1 ;;
    INC LR4 1 ; BLT.S LR6 {{ cr.ntiles }} tile ;;
{% endif %}
row_done:
    INC LR4 1 ; ADD LR1 LR1 {{ cr.arows }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.m }} row ;;
    ADD LR2 LR2 {{ cr.bhead }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
