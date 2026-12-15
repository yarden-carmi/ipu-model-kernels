{% macro row(mask, zero=false) %}
    MULT.RC.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endmacro %}
{% macro repeat_rows(count, bound, tag, zero=false) %}
{% if count <= 32 %}
{% for i in range(count) %}{{ row(cr.full, zero) }}{% endfor %}
{% else %}
    SET LR5 CR0 ;;
loop_{{ tag }}:
    MULT.RC.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR5 1 ; BLT.S LR5 {{ bound }} loop_{{ tag }} ;;
{% endif %}
{% endmacro %}
{% macro group(tag) %}
    {{ repeat_rows((2 * in0_d3) // 128, cr.full_loop_last, tag) }}
{% if (2 * in0_d3) % 128 %}{{ row(cr.tail) }}{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d2 % 2 == 0 and (2 * in0_d3) % 128 == 0 %}
flat_rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.last }} flat_rows ;;
{% elif in0_d2 % 2 == 0 %}
groups:
    {{ group('normal') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.groups_last }} groups ;;
{% else %}
planes:
{% if in0_d2 // 2 %}
    SET LR4 CR0 ;;
groups:
    {{ group('normal') }}
    INC LR4 1 ; BLT.S LR4 {{ cr.inner_last }} groups ;;
{% endif %}
    {{ repeat_rows(in0_d3 // 128, cr.odd_loop_last, 'odd') }}
{% if in0_d3 % 128 %}{{ row(cr.odd_tail) }}{% endif %}
    {{ repeat_rows((2 * in0_d3 + 127) // 128 - (in0_d3 + 127) // 128, lr.zero_loop_last, 'zero', true) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.plane_last }} planes ;;
{% endif %}
    HALT ;;
