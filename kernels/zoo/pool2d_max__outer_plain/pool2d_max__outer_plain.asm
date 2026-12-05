    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
column:
    SET LR3 LR1 ;;
    DEC LR3 4 ;;
    BGE.S LR3 CR0 left_ok ;;
    SET LR3 CR0 ;;
left_ok:
    SET LR4 LR1 ;;
    INC LR4 5 ;;
    BLT.S LR4 {{ cr.in0_d2 }} right_ok ;;
    SET LR4 {{ cr.in0_d2 }} ;;
right_ok:
    ADD LR3 LR3 LR3 ; ADD LR4 LR4 LR4 ; SET LR9 CR0 ;;
horizontal_half:
    ADD LR5 LR3 LR9 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; INC LR5 2 ;;
horizontal_loop:
    BGE.S LR5 LR4 horizontal_store ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR5 2 ;;
    BEQ CR0 CR0 horizontal_loop ;;
horizontal_store:
    ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_in0 }}.L {{ cr.horizontal }} LR9 ;;
    INC LR9 1 ;;
    SET LR8 CR1 ;;
    INC LR8 1 ;;
    BLT.S LR9 LR8 horizontal_half ;;
    SET LR2 CR0 ;;
    SET LR11 CR0 ;;
    LD.MULT R0 LR11 {{ cr.horizontal }} ;;
    INC LR11 1 ;;
    LD.MULT R1 LR11 {{ cr.horizontal }} ;;
    SET LR15 {{ cr.in0_d1 }} ;;
    DEC LR15 4 ;;
pixel:
    SET LR8 LR2 ;;
    DEC LR8 4 ;;
    BLT.S LR8 CR0 edge_pixel ;;
    BGE.S LR2 LR15 edge_pixel ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
{% for i in range(8) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR8 1 ;;
{% endfor %}
    BEQ CR0 CR0 pixel_store ;;
edge_pixel:
    SET LR6 LR2 ;;
    DEC LR6 4 ;;
    BGE.S LR6 CR0 top_ok ;;
    SET LR6 CR0 ;;
top_ok:
    SET LR7 LR2 ;;
    INC LR7 5 ;;
    BLT.S LR7 {{ cr.in0_d1 }} bottom_ok ;;
    SET LR7 {{ cr.in0_d1 }} ;;
bottom_ok:
    MULT.EE LR6 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
    SET LR8 LR6 ; SET LR11 LR7 ;;
    DEC LR8 1 ; DEC LR11 2 ;;
window_y:
    MULT.EE LR8 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR8 1 ; BLT.S LR8 LR11 window_y ;;
pixel_store:
    ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR2 ;;
    INC LR2 1 ;;
    SET LR8 CR1 ;;
    INC LR8 3 ;;
    BEQ LR2 LR8 interior_pixel ;;
    BLT.S LR2 {{ cr.in0_d1 }} pixel ;;
    BEQ CR0 CR0 pixels_done ;;
interior_pixel:
    SET LR8 LR2 ;;
    DEC LR8 4 ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
{% for i in range(8) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR8 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 LR15 interior_pixel ;;
    BEQ CR0 CR0 pixel ;;
pixels_done:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR1 ;;
    INC LR15 127 ;;
gather:
    LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR13 1 ; INC LR12 1 ;;
    ADDBI LRD10 1 ; BLT.S LR12 LR15 gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR14 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
gather_tail:
    LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR13 1 ;;
    ADDBI LRD10 1 ; BLT.S LR13 {{ cr.in0_d1 }} gather_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    INC LR14 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.in0_d2 }} column ;;
    HALT ;;
