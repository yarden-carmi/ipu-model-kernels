    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR11 CR0 ;;
channel:
    SET LR3 CR0 ;;
row:
    SET LR9 CR0 ;;
{% for chunk in range((in0_d3 + 127) // 128) %}
    LD.MULT R0 LR0 {{ cr.in0 }} ; ADD LR4 LR0 {{ cr.width }} ;;
    SET LR8 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 {{ [64, out0_d3 - chunk * 64] | min }} ;;
pixel_{{ chunk }}:
    MULT.EE LR8 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR9 {{ cr.one }}.L ;;
    INC LR8 1 ;;
    MULT.EE LR8 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    DEC LR8 1 ;;
    MULT.EE LR8 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ;;
    INC LR8 1 ;;
    MULT.EE LR8 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR11 1 ; INC LR8 1 ; INC LR9 1 ;;
    BLT.S LR11 LR10 pixel_{{ chunk }} ;;
    SET LR11 CR0 ; INC LR0 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR3 1 ;;
    INC LR1 1 ;;
    ADD LR0 LR0 {{ cr.width }} ; BLT.S LR3 {{ cr.oh }} row ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.count }} channel ;;
    HALT ;;
