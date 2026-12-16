{# Pack each key's head into a row, then reduce each query/key dot into
   successive lanes of the packed output plane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.headrows }}.L ; SET LR13 CR0 ; DEC LR0 1 ;;
pack_head:
    SET LR4 LR1 ; SET LR5 {{ cr.colk }}.L ;;
pack_key:
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR13 ; INC LR0 1 ;;
    MULT.RC.VE LR2 CR1 0 LR13 {{ cr.dotds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR0 ; ADD LR4 LR4 {{ cr.steps }}.H ; DEC LR5 1 ; BNE LR5 CR1 pack_key ;;
    ADD LR2 LR2 {{ cr.colk }}.H ; DEC LR3 1 ; BEQ LR3 CR1 pack_done ;;
    BLE.S LR2 {{ cr.lastlane }} pack_head ;;
    DEC LR2 128 ; INC LR1 1 ; B pack_head ;;
pack_done:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.headrows }}.L ; SET LR8 CR0 ; SET LR12 CR0 ;;
    DEC LR8 1 ; DEC LR14 1 ;;
head:
    SET LR4 LR1 ; SET LR5 {{ cr.headrows }}.H ;;
row:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR13 ; SET LR6 {{ cr.colk }}.L ; SET LR7 LR12 ;;
key:
    LD.MULT R0 LR7 {{ cr.packed }} ;;
    MULT.RC.VV LR2 R0 0 LR13 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dotds }}.L ; INC LR7 1 ; INC LR8 1 ;;
    BNE LR8 {{ cr.lastlane }} no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; SET LR8 LR14 ;;
no_store:
    DEC LR6 1 ; BNE LR6 CR1 key ;;
    ADD LR4 LR4 {{ cr.steps }}.L ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    BEQ LR8 LR14 head_stored ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; SET LR8 LR14 ;;
head_stored:
    ADD LR12 LR12 {{ cr.colk }}.L ; ADD LR2 LR2 {{ cr.colk }}.H ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    BLE.S LR2 {{ cr.lastlane }} head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
