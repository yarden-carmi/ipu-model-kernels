    SET LR0 CR0 ; SET LR15 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ; DEC LR15 1 ;;
batch:
    SET LR12 CR0 ; SET LR14 CR0 ;;
channel:
    SET LR13 CR0 ;;
spatial:
    SET LR8 LR14 ; SET LR9 CR0 ; ADD LR10 LR2 LR13 ;;
{% if bias %}
    SET LR3 CR0 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.w }} ;;
    INC LR8 1 ;;
    LD.MULT R1 LR8 {{ cr.w }} ;;
{% if k <= 128 %}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    ADD LR10 LR10 {{ cr.width }} ;;
{% if k > 1 %}
reduce_pipelined:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR3 128 ; MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    ADD LR10 LR10 {{ cr.width }} ; INC LR9 1 ; DEC LR3 127 ; BLT.S LR9 {{ cr.c128 }} reduce_pipelined ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR3 128 ; MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B reduction_done ;;
{% endif %}
{% else %}
    SET LR3 CR0 ; INC LR8 2 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    INC LR8 1 ;;
    LD.MULT R1 LR8 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR10 LR10 {{ cr.width }} ;;
    INC LR3 128 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ;;
    SET LR3 CR1 ;;
    BNE LR9 {{ cr.kcount }} reduce ;;
    B reduction_done ;;
{% endif %}
reduce:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR10 LR10 {{ cr.width }} ;;
    INC LR3 128 ; MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR3 127{% if k <= 128 %} ; BLT.S LR9 {{ cr.kcount }} reduce{% else %} ; BNE LR3 {{ cr.c128 }} no_carry{% endif %} ;;
{% if k > 128 %}
    SET LR3 CR0 ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.w }} ;;
    INC LR8 1 ;;
    LD.MULT R1 LR8 {{ cr.w }} ;;
no_carry:
{% endif %}
{% if k > 128 %}
    BLT.S LR9 {{ cr.kcount }} reduce ;;
{% endif %}
reduction_done:
    INC LR13 1 ;;
    BNE LR13 {{ cr.width }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; INC LR15 1 ; B next_channel ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.rowds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; INC LR15 1 ; B spatial ;;
next_channel:
    ADD LR14 LR14 {{ cr.wstride }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.channels }} channel ;;
    ADD LR2 LR2 LR4 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.batches }} batch ;;
    HALT ;;
