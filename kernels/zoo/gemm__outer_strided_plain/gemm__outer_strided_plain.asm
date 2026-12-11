    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR10 LR11 ;;
batch:
    SET LR6 LR15 ; SET LR4 {{ cr.minusone }} ;;
channel:
    SET LR7 {{ cr.tiles }} ; SET LR9 CR0 ;;
tile:
    SET LR2 LR8 ; SET LR3 {{ cr.k }} ;;
    ADD LR2 LR2 LR9 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; DEC LR3 1 ;;
{% if k > 1 %}
mac:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ; DEC LR3 1 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; BNE LR3 CR0 mac ;;
{% endif %}
mac_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR7 1 ; BEQ LR7 CR1 tile_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR9 1 ; SUB LR4 LR4 LR14 ; B tile ;;
tile_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR8 LR8 LR1 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
