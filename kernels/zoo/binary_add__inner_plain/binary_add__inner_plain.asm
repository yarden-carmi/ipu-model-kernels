{% macro add_row(mask, prefetch) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 {% if prefetch %}; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% if in0_d0 == 1 and in0_d2 == out0_d2 and (out0_d2 + 127) // 128 <= 32 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
outer_fast:
{% for i in range((out0_d2 + 127) // 128) %}
    MULT.VE LR0 CR1 0 LR0 {{ (cr.tail if loop.last else 'CR15') }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} {% if loop.last %}; SET LR4 LR1{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ (cr.tail if loop.last else 'CR15') }}.L {{ cr.qf_in1 }}.L ; ACC.ADD {% if not loop.last %}; SET LR4 LR1{% endif %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if loop.last else 'CR15') }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 {{ 1 + (((in0_d2 + 255) // 256) * 2 - ((out0_d2 + 127) // 128)) if loop.last else 1 }} ; LD.MULT R0 LR2 {{ cr.in0 }} {% if loop.last %}; INC LR7 1 ; BLT.S LR7 {{ cr.height_last }} outer_fast{% endif %} ;;
{% endfor %}
    HALT ;;
{% else %}
outer:
    SET LR2 LR5 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for i in range((out0_d2 + 127) // 128) %}
    {{ add_row(cr.tail if loop.last else 'CR15', not loop.last) }}
{% endfor %}
{% else %}
    SET LR6 CR0 ;;
chunks:
    {{ add_row('CR15', true) }}
    INC LR6 1 ; BLT.S LR6 {{ cr.chunk_last }} chunks ;;
    {{ add_row(cr.tail, false) }}
{% endif %}
{% if in0_d0 == 1 %}
    ADD LR5 LR5 {{ cr.input_group }} ; INC LR7 1 ; BLT.S LR7 {{ cr.height_last }} outer ;;
{% else %}
    ADD LR5 LR5 {{ cr.input_step }} ; INC LR8 1 ; INC LR7 1 ; BLT.S LR8 {{ cr.row_last }} next ;;
    SET LR8 CR0 ; SUB LR5 LR5 {{ cr.input_plane }} ; ADD LR5 LR5 {{ cr.input_group }} ;;
next:
    BLT.S LR7 {{ cr.height_last }} outer ;;
{% endif %}
    HALT ;;
{% endif %}
