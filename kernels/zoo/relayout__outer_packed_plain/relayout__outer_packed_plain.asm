{% macro rows(tag, count, limit, mask) %}
{% if count > 0 %}
{% if count <= 32 %}
{% for i in range(count) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR3 {{ limit }} {{ tag }} ; INC LR3 1 ;;
{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; DEC LR2 1 ; SET LR4 CR0 ;;
outer:
{% if in0_d1 // 256 %}
    SET LR5 CR0 ;;
group:
    {{ rows('fullrows', in0_d0 * 2, cr.group_rows, cr.full) }}
    BLT.S LR5 {{ cr.full_groups }} group ; INC LR5 1 ;;
{% endif %}
{% if in0_d1 % 256 %}
    {{ rows('valid', in0_d0 * (in0_d1 % 256) // 128, cr.valid_rows, cr.full) }}
{% if (in0_d0 * (in0_d1 % 256)) % 128 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
    {{ rows('padding', in0_d0 * 2 - (in0_d0 * (in0_d1 % 256) + 127) // 128, cr.zero_rows, cr.empty) }}
{% endif %}
    BLT.S LR4 {{ cr.outer_limit }} outer ; INC LR4 1 ;;
    HALT ;;
