{% set pack = [1, 128 // out0_d3] | max %}
{% if pack * out0_d3 <= 128 and (out0_d2 <= pack or out0_d2 % pack == 0) %}
{% set mask = cr.odd_tail if out0_d2 <= pack else cr.normal_tail %}
{% macro fast(prefetch) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.fast_limit }} fast_loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * ((out0_d2 + pack - 1) // pack) > 1 %}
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
    SET LR1 CR0 ; INC LR2 128 ; SET LR3 CR0 ;;
group:
    INC LR3 1 ; SET LR5 CR1 ;;
{% if ((pack * out0_d3 + 127) // 128) > 1 %}
chunk:
    INC LR5 1 ; BEQ LR5 {{ cr.chunks }} last_chunk ;;
    {{ row('CR15.L') }}
    B chunk ;;
last_chunk:
{% endif %}
{% if out0_d2 % pack != 0 %}
    BEQ LR3 {{ cr.groups }} last_group ;;
    {{ row(cr.normal_tail ~ '.L') }}
    B next ;;
last_group:
    {{ row(cr.odd_tail ~ '.L') }}
next:
    BNE LR3 {{ cr.groups }} continue ;;
    SET LR3 CR0 ;;
continue:
{% else %}
    {{ row(cr.normal_tail ~ '.L') }}
{% endif %}
    BLT.S LR4 {{ cr.limit }} group ;;
    HALT ;;
{% endif %}
