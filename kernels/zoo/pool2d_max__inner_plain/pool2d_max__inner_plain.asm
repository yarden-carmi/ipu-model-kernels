    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR4 CR0 ;;
row:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    ADD LR1 LR0 {{ cr.rowstep }} ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ;;
pixel:
    MULT.EE LR5 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ;;
    INC LR5 1 ; MULT.EE LR5 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    INC LR5 127 ; MULT.EE LR5 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    INC LR5 1 ; MULT.EE LR5 CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    DEC LR5 127 ; INC LR6 1 ;;
    {% if in0_d3 > 128 %}
    BNE LR5 {{ cr.boundary }} no_reload ;;
    INC LR0 1 ; INC LR1 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; SET LR5 CR0 ;;
no_reload:
    {% endif %}
    BLT.S LR6 {{ cr.ow }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR0 {{ 2 * ((in0_d3 + 127) // 128) - (1 if in0_d3 > 128 else 0) }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.oh }} row ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.channels_count }} channel ;;
    HALT ;;
