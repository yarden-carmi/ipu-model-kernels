{# LR4 traverses the view in height-major order. #}
height:
    SET LR9 CR0 ; ADD LR5 LR10 LR10 ;;
channel:
    LD.MULT R0 LR4 {{ cr.in2 }} ; SET LR11 LR4 ; SET LR12 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.width_tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
divide:
    BLT.S LR11 {{ cr.height }} divided ;;
    SUB LR11 LR11 {{ cr.height }} ; ADD LR12 LR12 {{ cr.width }} ; B divide ;;
divided:
    SET LR6 CR0 ; SET LR7 LR12 ; SET LR8 {{ cr.width }} ;;
    DEC LR6 1 ; DEC LR8 2 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
{% if out0_d3 > 1 %}
width:
    MULT.EE LR11 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR7 1 ; BLT.S LR6 LR8 width ;;
{% endif %}
    MULT.EE LR11 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ;;
    INC LR5 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR4 1 ;;
    ADD LR5 LR5 {{ cr.channel_step }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.channels }} channel ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.height }} height ;;
    HALT ;;
