{% set chunks = (in0_d2 + 127) // 128 %}
{% if chunks <= 32 %}
{% macro add_row(final) %}
{% for chunk in range(chunks) %}
{% set mask = cr.tail ~ '.L' if loop.last else 'CR15.L' %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR4 {{ cr.in1 }} ; SET LR5 LR1 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 {% if not (final and loop.last) %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} {% if not loop.last %}; INC LR4 1 {% elif not final %}; SET LR4 CR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.penultimate_row }} row {% else %}; HALT {% endif %} ;;
{% endfor %}
{% endmacro %}
{# Load one word ahead across row boundaries; peel the last row to avoid an out-of-bounds load. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d0 * in0_d1 > 1 %}
row:
    {{ add_row(false) }}
{% endif %}
    {{ add_row(true) }}
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
row:
    SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.last_chunk }} CR0 last ;;
chunk:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR4 {{ cr.in1 }} ; SET LR5 LR1 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR4 1 ; BLT.S LR4 {{ cr.penultimate_chunk }} chunk ;;
last:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR4 {{ cr.in1 }} ; SET LR5 LR1 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_row }} row ;;
    HALT ;;
{% endif %}
