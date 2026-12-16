{% if out0_d3 == 128 %}
    {# out row (h, t) = [-x[64:128], x[0:64]] of input row t*nin + h; out row index h*ntok + t #}
    SET LR11 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ; SET LR5 CR0 ;;
    INC LR2 1 ; SET LR8 CR0 ;;
    INC LR8 128 ; SET LR9 CR0 ;;
    INC LR9 128 ; SET LR10 CR0 ;;
    INC LR9 128 ;;
    INC LR10 192 ; SET LR7 CR8 ;;
    LD.MULT R0 LR11 {{ cr.sgn }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR8 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;
outer:
    ADD LR4 LR5 CR0 ; SET LR6 CR15 ;;
row:
    MULT.RC.VV LR10 R0 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR8 ; ADD LR3 LR4 CR0 ; INC LR1 1 ; DEC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ; INC LR2 1 ; ADD LR4 LR4 CR8 ; BNE LR6 CR0 row ;;
    INC LR5 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 outer ;;
    HALT ;;
{% else %}
    SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR4 CR0 ;;
    INC LR4 160 ; SET LR6 CR0 ;;
    INC LR6 96 ; SET LR7 CR0 ;;
    INC LR7 224 ; SET LR11 CR13 ;;
pair_loop:
    ADD LR8 LR9 CR0 ; ADD LR2 LR10 CR0 ;;
    ADD LR3 LR10 CR8 ; SET LR12 CR8 ;;
t_loop:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR1 ;;
    LD.MULT R0 LR5 {{ cr.negA }} ;;
    LD.MULT R1 LR5 {{ cr.posB }} ;;
    MULT.RC.VV LR4 R0 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR6 R1 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    MULT.RC.VV LR7 R0 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR4 R1 0 LR5 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.half }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR2 1 ; INC LR3 1 ;;
    ADD LR8 LR8 CR15 ; DEC LR12 1 ;;
    BNE LR12 CR0 t_loop ;;
    INC LR9 1 ; ADD LR10 LR10 CR8 ;;
    ADD LR10 LR10 CR8 ; DEC LR11 1 ;;
    BNE LR11 CR0 pair_loop ;;
    HALT ;;
{% endif %}
