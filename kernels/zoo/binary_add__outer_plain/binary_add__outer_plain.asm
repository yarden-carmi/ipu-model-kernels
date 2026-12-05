{% macro add(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro fast(mask, last) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if last %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.fast_limit }} fast_row{% endif %} ;;
{% endmacro %}
{% if out0_d1 > 128 and out0_d1 % 128 != 0 %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR0 CR0 ; SET LR2 CR0 ;;
row_loop:
    INC LR3 1 ; BEQ LR3 {{ cr.chunks }} partial ;;
    {{ add(cr.full ~ '.L') }}
    BLT.S LR1 {{ cr.rows }} row_loop ; HALT ;;
partial:
    {{ add(cr.tail ~ '.L') }}
    SET LR3 CR0 ; BLT.S LR1 {{ cr.rows }} row_loop ; HALT ;;
{% elif out0_d0 * out0_d2 * out0_d3 * ((out0_d1 + 127) // 128) > 1 %}
{% set mask = cr.tail ~ '.L' %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
fast_row:
    {{ fast(mask, false) }}
    {{ fast(mask, true) }}
{% else %}
    SET LR1 CR0 ;;
    {{ add(cr.tail ~ '.L') }}
    HALT ;;
{% endif %}
