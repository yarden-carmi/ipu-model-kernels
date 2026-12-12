{% if in0_d1 == 1 and out0_d1 == 1 %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    SET LR9 CR0 ;;
    INC LR9 125 ;;
small_row:
    SET LR7 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    DEC LR7 1 ;;
small_lane:
    MULT.EE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.mask }}.H ; INC LR2 1 ; INC LR7 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR7 LR9 small_lane ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.mask }}.H ; INC LR2 1 ; INC LR7 1 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% if out0_d2 > 128 %}
    BLT.S LR2 {{ cr.channels }} small_row ;;
{% endif %}
zero_row:
    MULT.EE LR0 CR0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} zero_row ;;
    HALT ;;
{% else %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    SET LR9 CR0 ;;
    INC LR9 127 ;;
row:
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
lane:
    BLT.S LR4 {{ cr.channels }} valid ;;
    MULT.EE LR5 CR0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.mask }}.H ; INC LR7 1 ; B next ;;
valid:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.mask }}.H ; ADD LR2 LR2 {{ cr.chunks }} ; INC LR3 1 ; INC LR7 1 ;;
    BLT.S LR3 {{ cr.width }} next ;;
    SET LR3 CR0 ; INC LR5 1 ; INC LR4 1 ;;
    BLT.S LR5 LR8 same_chunk ;;
    SET LR5 CR0 ; INC LR6 1 ;;
same_chunk:
    SET LR2 LR6 ;;
next:
    BLT.S LR7 LR9 lane ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
{% endif %}
