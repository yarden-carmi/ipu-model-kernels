{% set D = out0_d3 %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    INC LR1 128 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR5 CR0 ;;
    SET LR4 CR0 ; SET LR6 CR0 ;;
    INC LR4 64 ; INC LR6 160 ;;
    SET LR7 CR0 ; SET LR11 CR0 ;;
    INC LR7 96 ; ADD LR11 LR11 CR8 ;;
tok_loop:
    ADD LR8 LR9 CR0 ; ADD LR2 LR10 CR0 ;;
    SET LR3 CR0 ;;
    ADD LR3 LR3 CR13 ;;
row_loop:
{% if D == 128 %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR1 ;;
    LD.MULT R0 LR5 {{ cr.negA }} ;;
    LD.MULT R1 LR5 {{ cr.posB }} ;;
    MULT.RC.VV LR4 R0 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR4 R1 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR1 ;;
    LD.MULT R0 LR5 {{ cr.negA }} ;;
    LD.MULT R1 LR5 {{ cr.posB }} ;;
    MULT.RC.VV LR6 R0 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR7 R1 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR8 1 ;;
    DEC LR3 1 ;;
    BNE LR3 CR0 row_loop ;;
    ADD LR9 LR9 CR15 ; ADD LR10 LR10 CR13 ;;
    DEC LR11 1 ;;
    BNE LR11 CR0 tok_loop ;;
    HALT ;;
