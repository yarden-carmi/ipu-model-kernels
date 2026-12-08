{% macro row(mask) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR5 ; INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% if out0_d3 % 2 == 0 and out0_d2 <= 64 %}
{% macro piped(next) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR5 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if next %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR5 {{ lr.fast_limit }} fast_loop{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d1 * (out0_d3 // 2) > 1 %}
fast_loop:
    {{ piped(true) }}
{% endif %}
    {{ piped(false) }}
    HALT ;;
{% else %}
channel:
{% if out0_d3 // 2 %}
    SET LR7 CR0 ;;
group:
{% if (out0_d2 * 2 + 127) // 128 > 1 %}
    SET LR6 CR0 ;;
packed_loop:
    {{ row(cr.full ~ '.L') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.packed_chunks }} packed_loop ;;
{% endif %}
    {{ row(cr.packed_tail ~ '.L') }}
{% if out0_d3 // 2 > 1 %}
    INC LR7 1 ; BLT.S LR7 {{ cr.groups_limit }} group ;;
{% endif %}
{% endif %}
{% if out0_d3 % 2 %}
{% if (out0_d2 + 127) // 128 > 1 %}
    SET LR6 CR0 ;;
single_loop:
    {{ row(cr.full ~ '.L') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.single_chunks }} single_loop ;;
{% endif %}
    {{ row(cr.single_tail ~ '.L') }}
{% if (out0_d2 * 2 + 127) // 128 - (out0_d2 + 127) // 128 > 0 %}
    SET LR6 CR0 ;;
pad_loop:
    SET LR4 LR5 ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR6 1 ; BLT.S LR6 {{ lr.pad_limit }} pad_loop ;;
{% endif %}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.channel_limit }} channel ;;
    HALT ;;
{% endif %}
