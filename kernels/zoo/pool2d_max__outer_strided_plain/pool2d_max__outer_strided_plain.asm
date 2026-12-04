    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
out_y:
    SET LR5 LR1 ;;
{% if padding %}    DEC LR5 {{ padding }} ;;
    BGE.S LR5 CR0 top_ok ;;
    SET LR5 CR0 ;;
top_ok:
{% endif %}
    SET LR6 LR1 ;;
    INC LR6 {{ k }} ;;
{% if padding %}    DEC LR6 {{ padding }} ;;
{% endif %}    BLT.S LR6 {{ cr.h }} bottom_ok ;;
    SET LR6 {{ cr.h }} ;;
bottom_ok:
    SET LR15 CR0 ; SET LR9 CR0 ;;
    BEQ LR5 CR0 top_linear_done ;;
top_linear:
    ADD LR15 LR15 {{ cr.w }} ; INC LR9 1 ;;
    BLT.S LR9 LR5 top_linear ;;
top_linear_done:
    SET LR3 CR0 ; SET LR4 CR0 ;;
out_x:
    SET LR14 LR3 ;;
{% if padding %}    DEC LR14 {{ padding }} ;;
    BGE.S LR14 CR0 left_ok ;;
    SET LR14 CR0 ;;
left_ok:
{% endif %}
    SET LR13 LR3 ;;
    INC LR13 {{ k }} ;;
{% if padding %}    DEC LR13 {{ padding }} ;;
{% endif %}    BLT.S LR13 {{ cr.w }} right_ok ;;
    SET LR13 {{ cr.w }} ;;
right_ok:
    ADD LR7 LR15 LR14 ; SET LR8 CR0 ; SET LR9 LR5 ;;
divide:
    BLT.S LR7 {{ cr.plane }} divided ;;
    SUB LR7 LR7 {{ cr.plane }} ; INC LR8 1 ; B divide ;;
divided:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR4 {{ cr.single }}.L ;;
window_y:
    SET LR10 LR7 ; SET LR11 LR8 ; SET LR12 LR14 ;;
window_x:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.single }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR4 {{ cr.single }}.L ; INC LR10 1 ; INC LR12 1 ;;
    BLT.S LR10 {{ cr.plane }} x_no_wrap ;;
    SUB LR10 LR10 {{ cr.plane }} ; INC LR11 1 ;;
x_no_wrap:
    BLT.S LR12 LR13 window_x ;;
    ADD LR7 LR7 {{ cr.w }} ; INC LR9 1 ;;
row_wrap:
    BLT.S LR7 {{ cr.plane }} row_no_wrap ;;
    SUB LR7 LR7 {{ cr.plane }} ; INC LR8 1 ; B row_wrap ;;
row_no_wrap:
    BLT.S LR9 LR6 window_y ;;
    INC LR4 1 ; INC LR3 {{ stride }} ;;
    BEQ LR4 {{ cr.full_count }} store_full ;;
    BLT.S LR3 {{ cr.x_limit }} out_x ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B next_row ;;
store_full:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; SET LR4 CR0 ;;
    BLT.S LR3 {{ cr.x_limit }} out_x ;;
next_row:
    INC LR1 {{ stride }} ;;
    BLT.S LR1 {{ cr.y_limit }} out_y ;;
    HALT ;;
