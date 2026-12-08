{% macro row(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR5 ; INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% set chunks = (out0_d3 * 9 + 127) // 128 %}
{% set groups = out0_d2 // 9 %}
{% set rem = out0_d2 % 9 %}
{% if groups == 1 and rem and chunks == 1 %}
{% macro piped(mask, next) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR5 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if next %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 > 1 %}
channel_fast:
    {{ piped(cr.group_tail ~ '.L', true) }}
    {{ piped(cr.last_tail ~ '.L', true) }}
    INC LR8 1 ; BLT.S LR8 {{ cr.channel_penultimate }} channel_fast ;;
{% endif %}
    {{ piped(cr.group_tail ~ '.L', true) }}
    {{ piped(cr.last_tail ~ '.L', false) }}
    HALT ;;
{% else %}
channel:
{% if groups %}
    SET LR6 CR0 ;;
group:
{% if chunks > 1 %}
    SET LR7 CR0 ;;
chunk:
    {{ row(cr.full ~ '.L') }}
    INC LR7 1 ; BLT.S LR7 {{ cr.chunk_limit }} chunk ;;
{% endif %}
    {{ row(cr.group_tail ~ '.L') }}
{% if groups > 1 %}
    INC LR6 1 ; BLT.S LR6 {{ cr.group_limit }} group ;;
{% endif %}
{% endif %}
{% if rem %}
{% set valid = rem * out0_d3 %}
{% set used = (valid + 127) // 128 %}
{% for i in range(used) %}
    {{ row(cr.last_tail ~ '.L' if i == used - 1 else cr.full ~ '.L') }}
{% endfor %}
{% for i in range(chunks - used) %}
    SET LR4 LR5 ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endfor %}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.channel_limit }} channel ;;
    HALT ;;
{% endif %}
