{% set qi = cr.qf_in0 ~ '.L' %}
{% set full_rows = in0_d2 // pack %}
{% set tail_width = (in0_d2 % pack) * in0_d3 %}
{% macro prefetch() %}
    ADD LR1 LR1 {{ cr.step }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0
{% endmacro %}
{% macro first_pixel() %}
    SET LR1 LR12 ; SET LR10 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0
{% endmacro %}
{% macro row(w, bound, ds, tag, next_row=false, repeat=false) %}
    {# Reshape uses only byte 7 of LRD8; reset it in the first product. #}
    {% if w > 1 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 ; SET LR9 CR0 ; SET LR15 CR1 ; {{ prefetch() }} ;;
    {% if w > 2 %}
pixel_{{ tag }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 ; ADDBI LRD8 1 ; INC LR15 1 ; {{ prefetch() }} ; BLT.S LR15 {{ bound }} pixel_{{ tag }} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7
    {% if w > 1 %}; ADDBI LRD8 1{% else %}; SET LR9 CR0{% endif %}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1
    {% if repeat %}; INC LR10 1 ; BLT.S LR10 {{ cr.last_row }} row{% elif next_row %}; {{ prefetch() }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
    SUB LR11 LR0 CR1 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
scale_block:
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
plane:
    {{ first_pixel() }} {% if full_rows > 1 %}; B plane_loaded{% endif %} ;;
    {% if full_rows > 1 %}
row:
    {{ prefetch() }} ;;
    {% endif %}
plane_loaded:
    {% if full_rows %}
    {{ row(width, cr.width_pair ~ '.H', cr.valid ~ '.L', 'full', tail_width > 0 and full_rows == 1, full_rows > 1) }}
    {% endif %}
    {% if tail_width %}
    {% if full_rows > 1 %}{{ prefetch() }} ;;{% endif %}
    {{ row(tail_width, cr.tile_last, cr.tail ~ '.L', 'tail') }}
    {% endif %}
    ADDBI LRD6 1 ; INC LR13 1 ; INC.MODP2 LR14 CR1 7 ; BEQ LR13 {{ cr.last_channel }} done ;;
    {# Rewind and preload while testing whether the channel block continues. #}
    {{ first_pixel() }} ; BNE LR14 CR0 plane_loaded ;;
    INC LR12 1 ; SET LR6 CR0 ; SET LR7 CR0 ; B scale_block ;;
done:
    HALT ;;
