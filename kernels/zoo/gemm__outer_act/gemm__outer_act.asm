    SET LR0 CR0 ; SET LR3 CR0 ; SET LR15 {{ cr.batches }} ;;
    DEC LR3 1 ;;
batch:
    SET LR8 CR0 ; SET LR7 LR0 ;;
    INC LR8 {{ in0_d2 }} ;;
row:
    SET LR9 CR0 ; SET LR10 {{ cr.n }} ;;
channel:
{% for xbase in range(0, in0_d3, 128) %}
    SET LR11 LR9 ; SET LR4 CR0 ;;
    DEC LR11 1 ;;
    INC LR4 {{ xbase * ((in0_d1 + 127) // 128) }} ;;
    ADD LR4 LR4 LR7 ; LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ; INC LR11 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR0 ; INC LR11 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% for c in range((k + 127) // 128) %}
    LD.MULT R0 LR11 {{ cr.coeff }} ; INC LR11 1 ;;
    LD.MULT R1 LR11 {{ cr.coeff }} ; INC LR11 1 ; SET LR2 CR0 ;;
    SET LR5 LR4 ; SET LR6 CR0 ;;
    SUB LR5 LR5 {{ cr.pitch }} ;;
    DEC LR2 1 ; INC LR6 {{ [128, in0_d3 - xbase] | min }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.pitch }} ; DEC LR6 1 ;;
    BEQ LR6 CR0 final_{{ xbase }}_{{ c }} ;;
pixel_{{ xbase }}_{{ c }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR2 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.pitch }} ; DEC LR6 1 ; BNE LR6 CR1 pixel_{{ xbase }}_{{ c }} ;;
final_{{ xbase }}_{{ c }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR2 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ;;
    INC LR4 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.outmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endfor %}
    SET LR9 LR11 ;;
    INC LR9 1 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    INC LR7 {{ in0_d3 * ((in0_d1 + 127) // 128) }} ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    ADD LR0 LR0 {{ cr.batch_pitch }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
