{% set pack = 1 + ( [out0_d2, [1, 128 // out0_d3] | max] | min - 1) * (1 - [1, out0_d2 % ([out0_d2, [1, 128 // out0_d3] | max] | min)] | min) %}
{% if out0_d3 * pack <= 128 or (out0_d3 * pack) % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; DEC LR9 2 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR9 row ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
plane:
{% for chunk in range((out0_d3 * pack + 127) // 128) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.{{ 'H' if loop.last else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.plane_limit }} plane ;;
    HALT ;;
{% endif %}
