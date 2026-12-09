{# Width lanes avoid a transpose and let one input row serve a whole output row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR3 1 ;;
height_loop:
    SET LR6 CR0 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
channel_loop:
    SET LR7 CR0 ;;
width_loop:
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ; SUB LR9 LR4 {{ cr.pitch }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; SET LR10 CR0 ;;
dot_loop:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.pitch }} ;;
    LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; BLT.S LR10 {{ cr.k_last }} dot_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR7 1 ; INC LR4 1 ;;
    {% if in0_d3 > 128 %}
    SUB LR8 LR8 {{ cr.coeff_stride }} ; BLT.S LR7 {{ cr.pitch }} width_loop ; ADD LR8 LR8 {{ cr.coeff_stride }} ;;
    {% endif %}
    SUB LR4 LR4 {{ cr.pitch }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.n }} channel_loop ;;
    {% for i in range(1) %}SET LR10 CR0 ;;{% endfor %}
advance_height:
    ADD LR4 LR4 {{ cr.pitch }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.k }} advance_height ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.height }} height_loop ;;
    HALT ;;
