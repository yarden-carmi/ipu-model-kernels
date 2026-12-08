{% set pack = [1, 128 // out0_d0] | max %}
{% set groups = (out0_d2 + pack - 1) // pack %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR1 ;;
    DEC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
row:
{% for g in range(groups) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.{{ 'H' if g == groups - 1 else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% if g == groups - 1 %}; INC LR3 1 ; BLT.S LR3 {{ cr.pixels }} row{% endif %} ;;
{% endfor %}
    HALT ;;
