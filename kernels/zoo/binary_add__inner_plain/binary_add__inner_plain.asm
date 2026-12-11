    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR10 127 ; INC LR12 128 ;;
batch:
    SET LR5 CR0 ; SET LR6 CR0 ;;
column:
    SET LR7 CR0 ; SET LR4 LR6 ;;
chunk:
    SET LR2 LR4 ; SET LR3 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    DEC LR3 1 ;;
{% set count = [128, in0_d1] | min %}
{% if count > 1 %}
gather:
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; ADD LR2 LR2 {{ cr.stride }} ; INC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR3 {{ cr.full_limit }} gather ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT R1 LR9 {{ cr.operand }} ; SET LR11 LR1 ; INC LR3 1 ;;
    MULT.VE LR12 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR1 1 ; ADD LR4 LR4 {{ cr.chunk_stride }} ; INC LR7 1 ; BLT.S LR7 {{ cr.last_chunk }} chunk ;;
    INC LR9 1 ; INC LR5 1 ; BEQ LR5 LR10 next_block ;;
    BLT.S LR9 {{ cr.last_col }} column ;;
    BEQ CR0 CR0 next_batch ;;
next_block:
    SET LR5 CR0 ; INC LR6 1 ; BLT.S LR9 {{ cr.last_col }} column ;;
next_batch:
    HALT ;;
