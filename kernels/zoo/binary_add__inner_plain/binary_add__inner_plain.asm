    SET LR0 CR0 ; SET LR1 CR0 ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR1 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR1 ;;
    INC LR1 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR1 ;;
    INC LR1 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR1 ;;
    INC LR1 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.one }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.one }} ; SET LR1 CR0 ; INC LR2 128 ; SET LR3 CR0 ;;
{% macro row(mask) %}
    MULT.VE LR2 {{ cr.three }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR1 ; INC LR1 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
plane:
{% if out0_d3 > 128 %}
    SET LR4 CR0 ;;
full:
    {{ row('CR15.L') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.width_last }} full ;;
{% endif %}
    {{ row(cr.tail ~ '.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes }} plane ;;
    HALT ;;
