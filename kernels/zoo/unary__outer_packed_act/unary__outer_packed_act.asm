{% macro row(mask, zero=false) %}
    MULT.RC.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endmacro %}
{% macro repeats(n, mask, zero=false) %}
{% if n <= 32 %}
{% for i in range(n) %}{{ row(mask, zero) }}{% endfor %}
{% else %}
    SET LR5 CR0 ;;
loop_{{ caller_tag }}:
    MULT.RC.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR5 1 ; BLT.S LR5 {{ cr.last }} loop_{{ caller_tag }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if in0_d3 % 64 == 0 and in0_d0 <= 2 %}
flat_rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.odd_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.last }} flat_rows ;;
{% else %}
planes:
{% for g in range(in0_d3 // 64) %}
{% for r in range((64 * in0_d0 + 127) // 128) %}
    {{ row(cr.odd_tail if r == (64 * in0_d0 + 127) // 128 - 1 else cr.full) }}
{% endfor %}
{% endfor %}
{% if in0_d3 % 64 %}
{% for r in range((64 * in0_d0 + 127) // 128) %}
{% if r < ((in0_d3 % 64) * in0_d0 + 127) // 128 %}
    {{ row(cr.tail if r == ((in0_d3 % 64) * in0_d0 + 127) // 128 - 1 else cr.full) }}
{% else %}
    {{ row(cr.full, true) }}
{% endif %}
{% endfor %}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.groups_last }} planes ;;
{% endif %}
    HALT ;;
