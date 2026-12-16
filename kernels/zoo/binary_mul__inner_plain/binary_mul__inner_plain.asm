{% set full = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR12 CR13 ; SET LR13 CR13 ;;
    DEC LR3 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.scale }} LR8 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
outer:
    SET LR14 CR13 ; SET LR15 CR13 ; SET LR2 CR0 ;;
row:
    MULT.RC.VV LR8 R0 0 LR8 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD14 0 ;;
    ADDBI LRD14 2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.c63 }} row ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR0 1 ; BLT.S LR0 {{ cr.outrowsm1 }} outer ;;
    HALT ;;
