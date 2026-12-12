    SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ;;
    SET LR8 CR0 ; SET LR15 {{ cr.batches }} ;;
batch:
    SET LR9 CR0 ; SET LR12 CR0 ;;
pixel:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ;;
panel:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR2 LR11 ; SET LR3 LR8 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
dot:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
    BEQ LR7 {{ cr.msize }} dot_done ;;
    BLT.S LR3 {{ cr.width }} lane_ok ;;
    SET LR3 CR0 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
lane_ok:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; B dot ;;
dot_done:
    INC LR6 1 ;;
{% if n % 128 %}
    BEQ LR6 {{ cr.tiles }} tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; BLT.S LR6 {{ cr.tiles }} panel ;;
{% if n %}
    B next_pixel ;;
{% endif %}
{% if n % 128 %}
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
{% endif %}
next_pixel:
    SET LR11 LR2 ; SET LR8 LR3 ; INC LR9 1 ;;
    INC LR12 1 ;;
    BLT.S LR8 {{ cr.width }} pixel_lane_ok ;;
    SET LR8 CR0 ; INC LR11 1 ;;
pixel_lane_ok:
{% if (k * 16) % 128 %}
    BLT.S LR12 {{ cr.pack }} pack_ok ;;
    SET LR12 CR0 ;;
    BEQ LR8 CR0 pack_ok ;;
    SET LR8 CR0 ; INC LR11 1 ;;
pack_ok:
{% endif %}
    BLT.S LR9 {{ cr.rows }} pixel ;;
    DEC LR15 1 ;;
    BEQ LR8 CR0 batch_aligned ;;
    SET LR8 CR0 ; INC LR11 1 ;;
batch_aligned:
    BNE LR15 CR0 batch ;;
    HALT ;;
