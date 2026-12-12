    SET LR2 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
batch:
    SET LR7 CR0 ; SET LR1 CR0 ;;
channel:
    SET LR9 CR0 ; SET LR3 LR2 ;;
group:
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
packed_height:
    SET LR12 LR3 ; SET LR6 CR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
width:
    MULT.EE LR1 CR1 0 LR0 {{ cr.gather }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.masks }}.L ; LD.MULT R0 LR12 {{ cr.in1 }} ; INC LR14 1 ;;
    MULT.EE LR1 CR1 0 LR0 {{ cr.gather }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR14 {{ cr.masks }}.L ; ADD LR12 LR12 {{ cr.step }} ; INC LR6 1 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; BLT.S LR6 {{ cr.height_width }}.H width ;;
    INC LR9 1 ; ADD LR3 LR3 {{ cr.row_step }} ;;
    BGE.S LR9 {{ cr.height_width }}.L store ;;
    BLT.S LR14 {{ cr.packed_width }}.L packed_height ;;
store:
{% if out0_d2 % 2 %}
    BLT.S LR14 {{ cr.packed_width }}.L store_single ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    B stored ;;
{% if out0_d2 % 2 %}
store_single:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.packed_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endif %}
stored:
    BLT.S LR9 {{ cr.height_width }}.L group ;;
    INC LR7 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.last_lane }}.L no_wrap ;;
    SET LR1 CR0 ; INC LR2 1 ;;
no_wrap:
    BLT.S LR7 {{ cr.cb }}.L channel ;;
    ADD LR2 LR2 LR10 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.cb }}.H batch ;;
    HALT ;;
