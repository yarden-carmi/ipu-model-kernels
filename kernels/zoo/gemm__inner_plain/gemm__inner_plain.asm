    SET LR0 CR0 ; SET LR1 {{ cr.rows }} ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
    SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 128 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ;;
row:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 {{ cr.nm1 }} ;;
    INC LR7 1 ; SET LR3 CR0 ; LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
channel:
    MULT.RC.VV LR11 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR7 1 ; SET LR4 LR2 ; SET LR5 {{ cr.Cm1 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.w }} ;;
chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR4 1 ; INC LR7 1 ; DEC LR5 1 ; BEQ LR5 CR0 chunk_end ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.w }} ; B chunk ;;
chunk_end:
    INC LR3 1 ; DEC LR8 1 ; BEQ LR8 CR0 store ;;
    LD.MULT R0 LR7 {{ cr.w }} ; BEQ LR3 LR11 store ;;
    B channel ;;
store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR10 ; INC LR10 1 ; LD.MULT R0 LR0 {{ cr.scale_row }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    {% if n % 128 != 0 %}
    BLT.S LR8 CR0 tail_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; B stored ;;
tail_store:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
stored:
    BLT.S LR8 CR0 row_end ;;
    SET LR3 CR0 ; LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; B channel ;;
row_end:
    ADD LR2 LR2 {{ cr.pitch }} ; DEC LR1 1 ; BNE LR1 CR0 row ;;
    HALT ;;
