    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR14 128 ;;
batch:
    SET LR9 CR0 ; SET LR12 CR0 ; SET LR5 CR0 ;;
column:
    ADD LR2 LR11 LR12 ; SET LR6 CR0 {% if in0_d2 > 128 and inner < in0_d2 * in0_d3 %}; LD.MULT R1 LR13 {{ cr.operand }}{% endif %} ;;
channel:
    SET LR8 CR0 ;;
chunk:
    SET LR3 LR2 ; SET LR7 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
gather:
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; ADD LR3 LR3 {{ cr.width_chunks }} ; INC LR4 1 ; INC LR7 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR7 {{ cr.gather_limit }} gather ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR2 LR3 {{ cr.width_chunks }} {% if not (in0_d2 > 128 and inner < in0_d2 * in0_d3) %}; LD.MULT R1 LR1 {{ cr.operand }}{% endif %} ;;
    SET LR7 LR1 ;;
    MULT.VE LR14 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR1 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.chunk_last }} chunk ;;
    INC LR6 1 ; BLT.S LR6 {{ cr.channel_last }} channel ;;
    INC LR5 1 ; INC LR9 1 ; INC LR13 1 ;;
    BLT.S LR5 LR14 no_wrap ;;
    SET LR5 CR0 ; INC LR12 1 ;;
no_wrap:
    BLT.S LR9 {{ cr.column_last }} column ;;
    ADD LR11 LR11 {{ cr.batch_stride }} ; INC LR10 1 ; BLT.S LR10 LR15 batch ;;
    HALT ;;
