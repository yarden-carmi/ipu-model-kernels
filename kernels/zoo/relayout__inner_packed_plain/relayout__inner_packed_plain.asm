{# Copy a packed group, masking its logical tail and physical padding. #}
{% macro copy(mask) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
{% macro group(n, suffix, rows_last, mask, pad_last) %}
    {% if 0 < n // 128 <= 32 %}
    {% for i in range(n // 128) %}
    {{ copy(cr.active) }}
    {% endfor %}
    {% elif n // 128 > 32 %}
    SET LR4 CR0 ;;
rows_{{ suffix }}:
    {{ copy(cr.active) }}
    INC LR4 1 ; BLT.S LR4 {{ rows_last }} rows_{{ suffix }} ;;
    {% endif %}
    {% if n % 128 %}
    {{ copy(mask) }}
    {% endif %}
    {% if ((4 * in0_d3 + 255) // 256) * 2 - (n + 127) // 128 > 0 %}
    SET LR4 CR0 ;;
pad_{{ suffix }}:
    {{ copy(cr.zero_mask) }}
    INC LR4 1 ; BLT.S LR4 {{ pad_last }} pad_{{ suffix }} ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR5 CR0 ;;
outer:
    {% if in0_d1 // 4 %}
    SET LR3 CR0 ;;
groups:
    {{ group(4 * in0_d3, 'full', cr.full_rows_last, cr.full_mask, cr.pad_full_last) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.full_group_last }} groups ;;
    {% endif %}
    {% if in0_d1 % 4 %}
    {{ group((in0_d1 % 4) * in0_d3, 'tail', cr.tail_rows_last, cr.tail_mask, cr.pad_tail_last) }}
    {% endif %}
    INC LR5 1 ; BLT.S LR5 {{ cr.outer_last }} outer ;;
    HALT ;;
