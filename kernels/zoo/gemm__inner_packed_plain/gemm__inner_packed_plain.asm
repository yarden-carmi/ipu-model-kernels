    SET LR0 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
batch:
    SET LR13 CR0 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
xloop:
    SET LR11 LR13 ; SET LR10 LR14 ; SET LR9 CR0 ;;
    SET LR8 CR0 ;;
yloop:
    SET LR7 LR15 ; SET LR6 LR10 ; SET LR5 {{ cr.kcount }} ;;
{% if bias %}
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ;;
    INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ;;
    INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
reduce:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; ADD LR6 LR6 {{ cr.width }} ;;
    INC LR7 1 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR5 1 ; INC LR7 1 ;;
    BNE LR5 CR0 reduce ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; INC LR9 1 ; INC LR8 1 ;;
    ADD LR11 LR11 {{ cr.d3 }} ;;
    BLT.S LR11 {{ cr.c128 }} no_carry ;;
    DEC LR11 128 ; INC LR10 1 ;;
no_carry:
    BNE LR8 {{ cr.c8 }} no_group ;;
    BLE.S LR11 LR13 group_aligned ;;
    INC LR10 1 ;;
group_aligned:
    SET LR8 CR0 ; SET LR11 LR13 ;;
no_group:
    BLT.S LR9 {{ cr.d2 }} yloop ;;
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.d3 }} xloop ;;
    ADD LR14 LR14 {{ cr.batch }} ; DEC LR1 1 ;;
    BNE LR1 CR0 batch ;;
    HALT ;;
