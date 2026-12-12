    {# Gather channel lanes directly from in1; stream in0 and output by row. #}
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
batch:
    SET LR7 CR0 ; SET LR1 CR0 ;;
channel:
    SET LR9 CR0 ; SET LR3 LR2 ;;
height:
    SET LR12 LR3 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    DEC LR14 1 ; INC LR4 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
{% if out0_d3 > 1 %}
width:
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR14 {{ cr.masks }}.L ; ADD LR12 LR12 {{ cr.step }} ; INC LR14 1 ; INC LR6 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ; BLT.S LR6 {{ cr.last_lane }}.H width ;;
{% endif %}
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR14 {{ cr.masks }}.L ; INC LR14 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR9 1 ; ADD LR3 LR3 {{ cr.row_step }} ; BLT.S LR9 {{ cr.height }} height ;;
    INC LR7 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.last_lane }}.L no_wrap ;;
    SET LR1 CR0 ; INC LR2 1 ;;
no_wrap:
    BLT.S LR7 {{ cr.cb }}.L channel ;;
    ADD LR2 LR2 {{ cr.batch_adjust }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.cb }}.H batch ;;
    HALT ;;
