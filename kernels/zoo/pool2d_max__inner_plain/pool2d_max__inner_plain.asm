{% macro sample(idx, first, nextrow) %}
    MULT.EE LR{{ idx }} CR1 0 LR15 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR9 {{ cr.one }}.L{% if nextrow %} ; LD.MULT R0 LR{{ nextrow }} {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
{% macro pixels(rows, firstcol) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {% for r in range(rows) %}
    {% if not firstcol %}{{ sample(10, r == 0, 0) }}{% endif %}
    {{ sample(8, r == 0 and firstcol, 0) }}
    {{ sample(11, false, 5 + r if r + 1 < rows else 0) }}
    {% endfor %}
{% endmacro %}
{% macro advance(tag, body=false) %}
    INC LR9 1 ; INC LR8 2 ; INC LR10 2 ;;
    INC LR11 2{% if body %} ; INC LR7 1{% endif %} ;;
    BLT.S LR9 LR14 no_store_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; SET LR9 CR0 ;;
    INC LR12 1 ;;
no_store_{{ tag }}:
{% endmacro %}
{% macro output_row(rows, tag) %}
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 CR1 ;;
    {{ pixels(rows, true) }}
    {{ advance(tag ~ '_first') }}
    DEC LR10 1 ; SET LR7 CR1 ;;
pixel_{{ tag }}:
    {{ pixels(rows, false) }}
    {{ advance(tag ~ '_body', true) }}
    BLT.S LR7 {{ cr.ow }} pixel_{{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
channel:
    SET LR9 CR0 ; SET LR4 LR0 ;;
    ADD LR5 LR4 CR1 ;;
    {{ output_row(2, 'top') }}
    SET LR2 CR1 ;;
row:
    ADD LR4 LR0 CR1 ;;
    ADD LR5 LR4 CR1 ;;
    ADD LR6 LR5 CR1 ;;
    {{ output_row(3, 'body') }}
    INC LR0 2 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.oh }} row ;;
    {% if (out0_d2 * out0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    INC LR12 1 ;;
    {% endif %}
    INC LR0 2 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.channels_count }} channel ;;
    HALT ;;
