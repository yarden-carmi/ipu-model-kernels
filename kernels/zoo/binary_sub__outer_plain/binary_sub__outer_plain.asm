    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
outer:
    SET LR2 CR0 ; SET LR5 CR0 ;;
channel:
    LD.MULT R1 LR2 {{ cr.c0 }} ; SET LR6 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR4 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR4 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR1 1 ; INC LR8 1 ; BLT.S LR6 {{ cr.rows_end }} row ;;
    INC LR2 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.inner }} channel ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.in0_d0 }} outer ;;
    HALT ;;
