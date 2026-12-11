{# Copy each packed group, masking its physical padding. #}
{% macro group(tag, rows, mask) %}
{% if rows > 1 %}
    SET LR5 CR0 ;;
{{ tag }}_rows:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ; INC LR2 1 ; INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR5 {{ cr.group_rows if tag == 'full' else cr.last_rows }} {{ tag }}_rows ;;
{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; DEC LR2 1 ;;
{% if in0_d2 % 2 == 0 and (2 * in0_d1) % 128 == 0 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR3 {{ cr.total }} copy ;;
{% else %}
batch:
{% if in0_d2 >= 2 %}
    SET LR4 CR0 ;;
groups:
    {{ group('full', (2 * in0_d1 + 127) // 128, cr.group_tail) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.groups }} groups ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{ group('last', (in0_d1 + 127) // 128, cr.last_tail) }}
    {# Skip padding rows reserved for the second packed item. #}
{% if (2 * in0_d1 + 127) // 128 > (in0_d1 + 127) // 128 %}
    SET LR5 CR0 ;;
pad_rows:
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ; INC LR2 1 ; INC LR5 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR5 {{ cr.pad_rows }} pad_rows ;;
{% endif %}
{% endif %}
    DEC LR11 1 ; BNE LR11 CR1 batch ;;
{% endif %}
    HALT ;;
