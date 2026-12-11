{% if out0_d3 % 2 == 0 and ((2 * out0_d1) % 128 == 0 or 2 * out0_d1 <= 128) %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.normal_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 LR13 fast_loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 * ((out0_d3 + 1) // 2) * ((2 * out0_d1 + 127) // 128) > 1 %}
fast_loop:
    {{ fast(true) }}
{% endif %}
    {{ fast(false) }}
    HALT ;;
{% else %}
{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR2 128 ; SET LR6 CR0 ;;
group:
{% if out0_d3 % 2 %}
    INC LR3 1 ; INC LR6 1 ;;
    BEQ LR6 LR15 odd_group ;;
{% else %}
    INC LR3 1 ;;
{% endif %}
{% set blocks = (2 * out0_d1 + 127) // 128 %}
{% if blocks > 1 %}
    SET LR5 CR0 ;;
normal_full:
    {{ row('CR15.L') }}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.normal_count }} normal_full ;;
{% endif %}
    {{ row(cr.normal_tail ~ '.L') }}
    BLT.S LR3 LR14 group ;;
    HALT ;;
{% if out0_d3 % 2 %}
odd_group:
    SET LR6 CR0 ;;
{% set valid = (out0_d1 + 127) // 128 %}
{% if valid > 1 %}
    SET LR5 CR0 ;;
odd_full:
    {{ row('CR15.L') }}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.odd_count }} odd_full ;;
{% endif %}
    {{ row(cr.odd_tail ~ '.L') }}
{% if blocks > valid %}
    SET LR5 CR0 ;;
odd_zero:
    {{ row(cr.zero ~ '.L') }}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.zero_count }} odd_zero ;;
{% endif %}
    BLT.S LR3 LR14 group ;;
    HALT ;;
{% endif %}
{% endif %}
