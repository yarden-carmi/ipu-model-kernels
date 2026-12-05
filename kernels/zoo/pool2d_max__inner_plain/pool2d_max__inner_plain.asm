    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; SET LR4 CR0 ;;
channel:
    SET LR3 CR0 ;;
row:
    SET LR5 LR1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR6 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    INC LR5 {{ (in0_d3 + 127) // 128 }} ;;
    LD.MULT R1 LR5 {{ cr.in0 }} ;;
    SET LR8 LR7 ; SET LR9 LR7 ; SET LR10 LR7 ;;
    INC LR8 1 ; INC LR9 128 ; INC LR10 129 ;;
column:
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; INC LR6 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR7 2 ;;
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR8 2 ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.one }}.L ; INC LR9 2 ;;
    INC LR10 2 ;;
{% if in0_d3 > 128 %}
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BNE LR7 LR11 same_chunk ;;
    SET LR7 CR0 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    SET LR5 LR1 ;;
    INC LR5 {{ (in0_d3 + 127) // 128 }} ;;
    LD.MULT R1 LR5 {{ cr.in0 }} ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR8 1 ; INC LR9 128 ; INC LR10 129 ;;
same_chunk:
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.width }} column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; ADD LR1 LR1 {{ cr.rowstep }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.height }} row ;;
    SET LR4 CR0 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.nchannels }} channel ;;
    HALT ;;
