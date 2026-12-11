{# Prepare each packed RHS vector as a row, then reduce the products. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.heads }} ;;
head:
    SET LR11 CR0 ; SET LR12 {{ cr.cols }} ; SET LR13 LR1 ;;
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR10 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 8 ; INC LR9 9 ;;
stage:
    LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR10 ;;
    MULT.RC.VE LR14 CR1 0 LR10 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR11 ;;
    INC LR11 1 ; DEC LR12 1 ; INC LR15 1 ;;
    BEQ LR12 CR0 staged ;;
    ADD LR14 LR14 {{ cr.lanestep }} ; BLT.S LR15 LR9 next_lane ;;
    ADD LR1 LR1 LR8 ; SET LR14 CR0 ;;
    SET LR13 LR1 ;;
    SET LR15 CR0 ; B stage ;;
next_lane:
    BLT.S LR14 {{ cr.full }} stage ;;
    SET LR14 CR0 ; INC LR13 1 ; B stage ;;
staged:
    SET LR4 {{ cr.groups }} ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
    ADD LR15 LR15 {{ cr.cols }} ;;
    ADD LR15 LR15 {{ cr.cols }} ;;
    ADD LR15 LR15 {{ cr.cols }} ;;
    ADD LR15 LR15 {{ cr.cols }} ;;
group:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 LR0 ;;
    DEC LR5 1 ;;
query:
    SET LR8 CR0 ; SET LR9 {{ cr.cols }} ; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR10 ;;
column:
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR6 R0 0 LR10 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dotds }}.L ; INC LR5 1 ; INC LR8 1 ; DEC LR9 1 ; BGT.S LR9 CR1 column ;;
    ADD LR6 LR6 {{ cr.lanestep }} ;;
    BLT.S LR6 {{ cr.full }} query ;;
    SET LR6 CR0 ; INC LR7 1 ;;
    BLT.S LR5 LR15 query ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.storeds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; SET LR0 LR7 ; DEC LR4 1 ; BGT.S LR4 CR1 group ;;
    ADD LR1 LR1 {{ cr.headstep }} ; DEC LR3 1 ; BGT.S LR3 CR1 head ;;
    HALT ;;
