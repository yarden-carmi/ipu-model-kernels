{% macro sample(idx, first, nextrow, advance=false) %}
    MULT.EE LR{{ idx }} CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR9 {{ cr.one }}.L{% if nextrow %} ; LD.MULT R0 LR{{ nextrow }} {{ cr.in0 }}{% endif %}{% if advance %} ; INC LR8 2 ; INC LR10 2{% endif %} ;;
{% endmacro %}
{% macro pixels(rows, firstcol) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% for r in range(rows) %}
{% if not firstcol %}
    {{ sample(10, r == 0, 0) }}
{% endif %}
    {{ sample(8, r == 0 and firstcol, 0) }}
    {{ sample(11, false, 5 + r if r + 1 < rows else 0, not firstcol and r + 1 == rows) }}
{% endfor %}
{% endmacro %}
{% macro output_row(rows, label) %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
    INC LR11 1 ; SET LR10 CR0 ;;
    {{ pixels(rows, true) }}
    INC LR9 1 ; INC LR8 2 ; INC LR10 1 ;;
    INC LR11 2 ;;
{% if out0_d3 > 1 %}
pixel_{{ label }}:
    {{ pixels(rows, false) }}
    INC LR9 1 ; INC LR11 2 ; BLT.S LR9 {{ cr.ow_less_one }} pixel_{{ label }} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR4 LR0 ;;
    ADD LR5 LR4 {{ cr.channels_count }} ;;
    {{ output_row(2, 'top') }}
{% if out0_d2 > 1 %}
    SET LR3 CR0 ;;
    INC LR3 1 ;;
row:
    ADD LR4 LR0 {{ cr.channels_count }} ;;
    ADD LR5 LR4 {{ cr.channels_count }} ;;
    ADD LR6 LR5 {{ cr.channels_count }} ;;
    {{ output_row(3, 'body') }}
    ADD LR0 LR0 {{ cr.channels_count }} ; INC LR3 1 ;;
    ADD LR0 LR0 {{ cr.channels_count }} ; BLT.S LR3 {{ cr.oh }} row ;;
{% endif %}
    INC LR2 1 ;;
    SET LR0 LR2 ; BLT.S LR2 {{ cr.channels_count }} channel ;;
    HALT ;;
