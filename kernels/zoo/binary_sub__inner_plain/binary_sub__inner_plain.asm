{% macro row(mask, prefetch, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} {% if branch %}; BLT.S LR1 {{ cr.penultimate }} loop{% endif %}{% endif %} ;;
{% endmacro %}
{% set chunks = (out0_d1 + 127) // 128 %}
{% set rows = out0_d0 * chunks %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% if chunks == 1 or out0_d1 % 128 == 0 or out0_d0 == 1 %}
{% if rows <= 32 %}
{% for i in range(rows - 1) %}{{ row(cr.mask, true) }}{% endfor %}
{% else %}
loop:
    {{ row(cr.mask, true, true) }}
{% endif %}
    {{ row(cr.tail, false) }}
{% else %}
{% macro batch(label, final) %}
{% if chunks <= 32 %}
{% for j in range(chunks - 1) %}{{ row(cr.mask, true) }}{% endfor %}
{% else %}
    SET LR5 CR0 ;;
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.chunk_penultimate }} {{ label }} ;;
{% endif %}
    {{ row(cr.tail, not final) }}
{% endmacro %}
batch_loop:
    {{ batch('chunk_loop', false) }}
    INC LR6 1 ; BLT.S LR6 {{ cr.batch_penultimate }} batch_loop ;;
    {{ batch('last_chunk_loop', true) }}
{% endif %}
    HALT ;;
