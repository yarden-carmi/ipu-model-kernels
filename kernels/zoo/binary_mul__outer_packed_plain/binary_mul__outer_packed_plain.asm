{% if in0_d1 % 32 == 0 and in0_d2 % 4 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR0 1 ; DEC LR12 2 ;;
{% if in0_d0 * in0_d3 * ((in0_d2 + 3) // 4) * ((in0_d1 * 4 + 127) // 128) > 1 %}
dense:
    MULT.VE LR1 {{ cr.scale }} 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR4 LR12 dense ;;
{% endif %}
    MULT.VE LR1 {{ cr.scale }} 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR0 1 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
group:
    SET LR2 CR0 ; SET LR4 LR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ {{ cr.ic }} CR1 tail ;;
loop:
    MULT.VE LR1 {{ cr.scale }} 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    INC LR0 1 ; INC LR2 1 ; BLT.S LR2 LR11 loop ;;
tail:
    MULT.VE LR1 {{ cr.scale }} 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.channel_stride }} group ;;
    HALT ;;
{% endif %}
