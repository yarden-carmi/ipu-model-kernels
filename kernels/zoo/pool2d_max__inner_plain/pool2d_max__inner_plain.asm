    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR4 LR1 ;;
column:
    SET LR5 LR4 ; SET LR6 CR0 ; SET LR7 LR3 ;;
    DEC LR6 1 ;;
    ADD LR7 LR7 LR7 ;;
    INC.MODP2 LR7 CR0 7 ;;
    SET LR8 LR7 ; SET LR9 LR7 ; SET LR10 LR7 ;;
    INC LR8 1 ; INC LR9 128 ; INC LR10 129 ;;
row:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR5 {{ (in0_d3 + 127) // 128 }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; LD.MULT R1 LR5 {{ cr.in0 }} ; INC LR6 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR5 {{ (in0_d3 + 127) // 128 }} ; BLT.S LR6 {{ cr.height }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR3 1 ;;
{% if in0_d3 > 128 %}
    SET LR11 CR0 ;;
    INC LR11 64 ;;
    BNE LR3 LR11 same_chunk ;;
    INC LR4 1 ;;
same_chunk:
{% endif %}
    BLT.S LR3 {{ cr.width }} column ;;
    ADD LR1 LR1 {{ cr.plane }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.nchannels }} channel ;;
    HALT ;;
