    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.heads }}.H ; SET LR4 CR0 ; DEC LR0 1 ;;
    INC LR4 128 ; SET LR15 CR0 ; SET LR13 CR1 ;;
head:
    SET LR5 {{ cr.sizes }}.L ; SET LR6 LR1 ; SET LR14 LR2 ;;
    INC LR14 128 ;;
{% macro stage_a(dest) %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR15 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR4 ;;
    MULT.RC.VE LR2 CR1 0 LR15 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.rotated }} {{ dest }} ;;
{% endmacro %}
row:
    {{ stage_a('LR15') }}
    BEQ LR5 CR1 single_stage ;;
    ADD LR6 LR6 {{ cr.strides }}.L ;;
    {{ stage_a('LR13') }}
    SUB LR6 LR6 {{ cr.strides }}.L ;;
    LD.MULT R1 LR13 {{ cr.rotated }} ; B staged ;;
single_stage:
    LD.MULT R1 LR15 {{ cr.rotated }} ;;
staged:
    SET LR7 LR1 ; SET LR8 CR0 ; SET LR9 {{ cr.sizes }}.H ;;
    SET LR11 {{ cr.sizes }}.H ; LD.MULT R0 LR15 {{ cr.rotated }} ; DEC LR8 1 ;;
    DEC LR11 1 ;;
col:
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR4 ;;
    MULT.RC.VV LR14 R0 0 LR15 {{ cr.ds_k }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ds_k }}.L ; INC LR8 1 ;;
    MULT.RC.VV LR14 R1 0 LR15 {{ cr.ds_k }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.ds_k }}.L ; INC LR11 1 ; ADD LR7 LR7 {{ cr.strides }}.H ; DEC LR9 1 ; BNE LR9 CR1 col ;;
    DEC LR5 1 ; BEQ LR5 CR1 single ;;
    ADD LR6 LR6 {{ cr.strides }}.L ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_out }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ; ADD LR6 LR6 {{ cr.strides }}.L ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    B next ;;
single:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_out }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ;;
next:
    ADD LR2 LR2 {{ cr.heads }}.L ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    BLT.S LR2 LR4 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
