{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro fast(mask) %}
    SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
fast_loop:
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.fast_limit }} fast_loop ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% endmacro %}
    INC LR2 128 ;;
{% if out0_d2 % (128 // out0_d3) == 0 %}
{% if out0_d1 * out0_d0 * ((out0_d2 + (128 // out0_d3) - 1) // (128 // out0_d3)) == 1 %}
    {{ row('CR15.L') }}
{% else %}
    {{ fast('CR15.L') }}
{% endif %}
{% elif out0_d2 <= (128 // out0_d3) %}
{% if out0_d1 * out0_d0 == 1 %}
    {{ row(cr.tail ~ '.L') }}
{% else %}
    {{ fast(cr.tail ~ '.L') }}
{% endif %}
{% else %}
plane:
    SET LR3 CR0 ;;
full:
    {{ row('CR15.L') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.plane_full }} full ;;
    {{ row(cr.tail ~ '.L') }}
    BLT.S LR4 {{ cr.last }} plane ;;
{% endif %}
    HALT ;;
