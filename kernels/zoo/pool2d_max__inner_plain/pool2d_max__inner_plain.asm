{% set chunks = (in0_d3 + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
row:
    SET LR9 CR0 ;;
    {% for chunk in range(chunks) %}
    LD.MULT R0 LR0 {{ cr.in0 }} ; ADD LR3 LR0 {{ cr.width }} ;;
    LD.MULT R1 LR3 {{ cr.in0 }} ; SET LR8 CR0 ;;
    SET LR11 CR1 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 128 ; INC LR13 129 ;;
    SET LR10 CR0 ;;
    INC LR10 {{ [64, out0_d3 - chunk * 64] | min }} ;;
pixel_{{ chunk }}:
    MULT.EE LR8 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR9 {{ cr.one }}.L ;;
    MULT.EE LR11 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; INC LR8 2 ;;
    MULT.EE LR12 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; INC LR11 2 ;;
    MULT.EE LR13 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR9 {{ cr.one }}.L ; INC LR12 2 ;;
    INC LR13 2 ; INC LR9 1 ; DEC LR10 1 ;;
    BLT.S CR0 LR10 pixel_{{ chunk }} ;;
    INC LR0 1 ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    ADD LR0 LR0 {{ cr.width }} ; INC LR2 1 ; INC LR1 1 ;;
    BLT.S LR2 {{ cr.total }} row ;;
    HALT ;;
