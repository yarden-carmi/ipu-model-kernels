    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ; INC LR9 127 ;;
item:
    SET LR4 LR2 ; SET LR5 LR3 ; SET LR8 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; SET LR6 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
elem:
{% if out0_d1 % 128 == 0 %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; ADD LR4 LR4 {{ cr.step }} ; INC LR6 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR6 LR9 elem ;;
{% else %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; ADD LR4 LR4 {{ cr.step }} ; BLT.S LR5 {{ cr.threshold }} no_carry ;;
    INC LR4 1 ; INC.MODP2 LR5 {{ cr.rem }} 7 ; INC LR6 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR6 LR9 elem ;;
    BEQ CR0 CR0 elem_done ;;
no_carry:
    INC.MODP2 LR5 {{ cr.rem }} 7 ; INC LR6 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR6 LR9 elem ;;
{% endif %}
elem_done:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; SET LR10 LR1 ; INC LR1 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.chunks_last }} chunk ;;
    INC LR3 1 ; INC LR7 1 ; BLT.S LR3 LR9 next_item ;;
    SET LR3 CR0 ; INC LR2 1 ;;
next_item:
    BLT.S LR7 {{ cr.item_last }} item ;;
{% if out0_d1 % 256 != 0 %}
pad:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; SET LR10 LR1 ; INC LR1 1 ; BLT.S LR1 {{ cr.pad_last }} pad ;;
{% endif %}
    HALT ;;
