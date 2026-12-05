    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
row:
    SET LR9 CR0 ;;
    {% for chunk in range((in0_d3 + 127) // 128) %}
    SET LR3 LR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    {% if chunk %}INC LR3 {{ chunk }} ;;{% endif %}
    ADD LR6 LR3 {{ cr.chunks }} ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    LD.MULT R1 LR6 {{ cr.in0 }} ;;
pixel_{{ chunk }}:
    MULT.EE LR8 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR9 {{ cr.one }}.L ;;
    INC LR8 1 ;;
    MULT.EE LR8 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; ADD LR11 LR8 {{ cr.offset }} ;;
    MULT.EE LR11 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ;;
    DEC LR11 1 ;;
    MULT.EE LR11 CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ;;
    INC LR8 1 ; INC LR9 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr['count' ~ chunk] }} pixel_{{ chunk }} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR0 LR0 {{ cr.step }} ; INC LR2 1 ;;
    INC LR1 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
