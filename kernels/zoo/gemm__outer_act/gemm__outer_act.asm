{% macro mac(src, op='ACC.ADD') %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ; SET LR5 CR0 ;;
pixel:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
tile:
    SET LR2 LR4 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ; DEC LR1 1 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
channel:
    {{ mac('LR1') }} ; INC LR1 1 ;;
    {{ mac('LR1') }} ; INC LR10 1 ; BEQ LR1 {{ cr.lanes }} boundary ;;
    BLT.S LR10 {{ cr.k }} channel ;;
    B store ;;
boundary:
    BEQ LR10 {{ cr.k }} store ;;
    SET LR1 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    DEC LR1 1 ; B channel ;;
store:
    BLT.S LR6 {{ cr.last }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    SET LR4 LR2 ; INC LR5 1 ; BLT.S LR5 {{ cr.m_last }} next_pixel ;;
    HALT ;;
next_pixel:
    INC LR4 1 ; B pixel ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; B tile ;;
