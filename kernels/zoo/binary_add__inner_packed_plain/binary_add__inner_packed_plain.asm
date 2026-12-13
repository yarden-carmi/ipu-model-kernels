{% macro add(mask, prefetch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR6 1 ; BGT.S LR6 CR1 row{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR7 CR0 ;;
batch:
    SET LR6 LR11 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if (out0_d1 * out0_d2 + 127) // 128 > 1 %}
row:
    {{ add('CR15.L', true) }}
{% endif %}
    {{ add(cr.packed_tail ~ '.L') }}
{% if out0_d0 > 1 %}
    INC LR7 1 ; BLT.S LR7 LR10 batch ;;
{% endif %}
    HALT ;;
