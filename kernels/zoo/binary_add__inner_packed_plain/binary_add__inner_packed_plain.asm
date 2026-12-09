{% macro row(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR4 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR5 1 ;;
{% endmacro %}
{% set chunks = (4 * out0_d3 + 127) // 128 %}
{% set valid = ((out0_d2 - 1) % 4 + 1) * out0_d3 %}
{% if out0_d2 % 4 == 0 and (chunks == 1 or (4 * out0_d3) % 128 == 0) and out0_d0 * out0_d1 * (out0_d2 // 4) * chunks > 1 %}
{% macro fast(last) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if last %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ cr.flat_limit }} fast_row{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.minus_one }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
fast_row:
    {{ fast(false) }}
    {{ fast(true) }}
{% else %}
    SET LR5 CR0 ; SET LR7 CR0 ;;
channel:
{% if out0_d2 > 4 %}
    SET LR6 CR0 ;;
group:
{% for i in range(chunks) %}
    {{ row(cr.tail ~ '.L' if i == chunks - 1 else cr.full ~ '.L') }}
{% endfor %}
    INC LR6 1 ; BLT.S LR6 {{ cr.fast_limit }} group ;;
{% endif %}
{% for i in range(chunks) %}
    {{ row(cr.full ~ '.L' if (i + 1) * 128 <= valid else (cr.last_mask ~ '.L' if i * 128 < valid else cr.width ~ '.L')) }}
{% endfor %}
    INC LR7 1 ; BLT.S LR7 {{ cr.limit }} channel ;;
    HALT ;;
{% endif %}
