    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% if in0_d1 <= 128 %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
single_pixel:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_pixel }} single_pixel ;;
{% else %}
pixel:
{% for b in range((in0_d1 + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ (cr.tail if b == (in0_d1 + 127) // 128 - 1 else cr.active) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    SET LR1 CR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_pixel }} pixel ;;
{% endif %}
    HALT ;;
