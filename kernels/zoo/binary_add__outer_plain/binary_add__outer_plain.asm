    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
    INC LR1 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR1 ;;
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; INC LR2 128 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR4 1 ;;
{% if out0_d0 * out0_d1 * out0_d3 * ((out0_d2 + 127) // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 LR4 ;;
    MULT.EE LR2 {{ cr.half }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR5 LR3 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR4 1 ; INC LR3 1 ; BLT.S LR4 {{ cr.last }} loop ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR2 {{ cr.half }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    HALT ;;
