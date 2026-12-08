{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% macro piped(mask, prefetch, branch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if branch %} ; BLT.S LR1 {{ cr.group_limit }} groups{% endif %} ;;
{% endmacro %}
{% set chunks = (out0_d1 + 127) // 128 %}
{% if chunks <= 32 %}
    SET LR1 CR0 ; SET LR4 {{ cr.minus_one }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * out0_d2 > 1 %}
groups:
{% for i in range(chunks) %}
    {{ piped(cr.tail ~ '.L' if i == chunks - 1 else cr.row_mask ~ '.L', true, i == chunks - 1) }}
{% endfor %}
{% endif %}
{% for i in range(chunks) %}
    {{ piped(cr.tail ~ '.L' if i == chunks - 1 else cr.row_mask ~ '.L', i != chunks - 1, false) }}
{% endfor %}
    HALT ;;
{% else %}
    SET LR1 CR0 ; INC LR2 128 ; SET LR3 {{ cr.full_chunks }} ;;
loop:
{% if out0_d1 % 128 == 0 %}
    {{ add_row(cr.row_mask ~ '.L') }}
{% elif out0_d1 <= 128 %}
    {{ add_row(cr.tail ~ '.L') }}
{% else %}
    DEC LR3 1 ; BEQ LR3 CR0 last ;;
    {{ add_row(cr.row_mask ~ '.L') }}
    B next ;;
last:
    {{ add_row(cr.tail ~ '.L') }}
    SET LR3 {{ cr.full_chunks }} ;;
next:
{% endif %}
    BLT.S LR4 {{ cr.last_row }} loop ;;
    HALT ;;
{% endif %}
