{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
{% set pack = [1, 128 // out0_d2] | max %}
{% set group_count = (out0_d1 + pack - 1) // pack %}
{% macro piped(mask, next, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if next %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} {% if branch %}; BLT.S LR5 {{ cr.outer_limit }} pipeloop{% endif %} ;;
{% endmacro %}
{% if out0_d2 <= 128 and group_count <= 32 and out0_d0 * out0_d3 > 1 %}
    SET LR5 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
pipeloop:
{% for g in range(group_count) %}
    {{ piped(cr.tail ~ '.L' if g == group_count - 1 else cr.regular ~ '.L', true, g == group_count - 1) }}
{% endfor %}
{% for g in range(group_count) %}
    {{ piped(cr.tail ~ '.L' if g == group_count - 1 else cr.regular ~ '.L', g != group_count - 1) }}
{% endfor %}
{% elif out0_d2 <= 128 %}
    SET LR3 {{ cr.groups }} ;;
loop:
{% if (out0_d1 % (128 // out0_d2)) != 0 and out0_d1 > (128 // out0_d2) %}
    DEC LR3 1 ; BEQ LR3 CR1 last ;;
    {{ add_row(cr.regular ~ '.L') }}
    B next ;;
last:
    {{ add_row(cr.tail ~ '.L') }}
    SET LR3 {{ cr.groups }} ;;
next:
{% elif out0_d1 <= (128 // out0_d2) %}
    {{ add_row(cr.tail ~ '.L') }}
{% else %}
    {{ add_row(cr.regular ~ '.L') }}
{% endif %}
    BLT.S LR4 {{ cr.limit }} loop ;;
{% else %}
    SET LR3 {{ cr.chunks }} ;;
loop:
{% if out0_d2 % 128 != 0 %}
    DEC LR3 1 ; BEQ LR3 CR1 last ;;
    {{ add_row(cr.full ~ '.L') }}
    B next ;;
last:
    {{ add_row(cr.chunk_tail ~ '.L') }}
    SET LR3 {{ cr.chunks }} ;;
next:
{% else %}
    {{ add_row(cr.full ~ '.L') }}
{% endif %}
    BLT.S LR4 {{ cr.limit }} loop ;;
{% endif %}
    HALT ;;
