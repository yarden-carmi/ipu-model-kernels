    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR1 ;;
    DEC LR5 1 ;;
batch:
    SET LR7 CR1 ; SET LR3 LR4 ;;
pixel:
{% if (out0_d2 + 127) // 128 <= 32 %}
    SET LR1 LR3 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% for chunk in range((out0_d2 + 127) // 128 - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR5 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endfor %}
{% else %}
    SET LR1 LR3 ; SET LR8 CR0 ;;
full:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR5 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.chunks_minus_one }} full ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR3 LR3 {{ cr.pixel_step }} ; INC LR7 1 ; BLT.S LR7 {{ cr.pixels }} pixel ;;
    ADD LR4 LR4 {{ cr.chunks }} ; INC LR6 1 ; BLT.S LR6 {{ cr.batches }} batch ;;
    HALT ;;
