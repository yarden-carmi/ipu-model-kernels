    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    BNE {{ cr.chunklimit }} {{ cr.two }} row ;;
fastrow:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% macro full_chunk() %}
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% endmacro %}
{% for i in range(2) %}{{ full_chunk() }}{% endfor %}
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR1 {{ cr.limit }} fastrow ;;
    HALT ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR3 CR0 ;;
    BGE.S LR3 {{ cr.chunklimit }} tail ;;
chunk:
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR2 1 ; BLT.S LR3 {{ cr.chunklimit }} chunk ;;
tail:
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR1 {{ cr.limit }} row ;;
    HALT ;;
