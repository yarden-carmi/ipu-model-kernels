{# Input rows have M in lanes; output rows have N in lanes. #}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR15 {{ cr.batches }} ; SET LR12 CR0 ; DEC LR10 1 ;;
batch:
    SET LR8 CR0 ; SET LR9 CR0 ;;
pixel:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ;;
panel:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SUB LR2 LR11 {{ cr.pitch }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR2 LR11 ; SET LR3 LR8 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if k > 1 %}
dot:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.pitch }} ; INC LR7 1 ;;
    INC LR3 {{ in0_d1 % 128 }} ;;
{% if in0_d1 % 128 %}
    BLT.S LR3 {{ cr.width }} no_carry ;;
    DEC LR3 128 ; INC LR2 1 ;;
no_carry:
{% endif %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR7 {{ cr.klast }} dot ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ;;
{% if n % 128 %}
    BEQ LR6 {{ cr.tiles }} tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; BLT.S LR6 {{ cr.tiles }} panel ;;
{% if n % 128 %}
    B next_pixel ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
next_pixel:
{% endif %}
    INC LR8 1 ; INC LR9 1 ;;
    BLT.S LR8 {{ cr.width }} lane_ok ;;
    SET LR8 CR0 ; INC LR11 1 ;;
lane_ok:
    BLT.S LR9 {{ cr.msize }} pixel ;;
    ADD LR12 LR12 {{ cr.batchstep }} ; DEC LR15 1 ;;
    SET LR11 LR12 ; BNE LR15 CR0 batch ;;
    HALT ;;
