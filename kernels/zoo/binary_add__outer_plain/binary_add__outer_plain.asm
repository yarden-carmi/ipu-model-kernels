    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.tail }}.H {{ cr.qf_in0 }}.L {{ cr.one }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.one }} ; SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 {{ cr.offset }} ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
group:
{% if (out0_d2 + 127) // 128 <= 32 %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% for chunk in range((out0_d2 + 127) // 128) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; INC LR7 1 ;;
    MULT.EE LR6 {{ cr.half }} 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.{{ 'L' if loop.last else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 {% if loop.last %}; INC LR4 1 ; BLT.S LR4 {{ cr.last_group }} group{% else %}; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% else %}
    SET LR3 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
chunk:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ; INC LR5 1 ; INC LR7 1 ;;
    BEQ LR3 {{ cr.chunks }} last ;;
    MULT.EE LR6 {{ cr.half }} 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR3 {{ cr.chunks }} chunk ;;
last:
    MULT.EE LR6 {{ cr.half }} 0 LR0 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR4 1 ; BLT.S LR4 {{ cr.last_group }} group ;;
{% endif %}
    HALT ;;
