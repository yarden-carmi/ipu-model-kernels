{% set b = in0_d0 %}
{% set h = in0_d1 %}
{% set w = in0_d2 %}
{% set group = (64 * b + 127) // 128 %}
{% set plane_rows = ((h + 63) // 64) * group %}
{% set stride = out0_d0 * out0_d1 %}
{% set dw_rows = stride % w * plane_rows %}
{% set dh_words = (stride // w % h) * b + stride // (h * w) %}

{% macro literal(reg, n) %}
    SET {{ reg }} CR0 ;;
    {% if 0 < n < 256 %}
    INC {{ reg }} {{ n }} ;;
    {% endif %}
    {% if n >= 256 %}
    {% for p in [16777216, 65536, 256, 1] %}
        {% if n >= 256 * p %}
        {% for bit in range(8) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
        {% endfor %}
        {% endif %}
        {% if n // p % 256 %}
    INC {{ reg }} {{ n // p % 256 }} ;;
        {% endif %}
    {% endfor %}
    {% endif %}
{% endmacro %}

# Decode the first flat address of each logical item into stored coordinates.
{% macro split(tag, radix, limit, row_scale, lane_scale, grouped=false) %}
    {% for bit in range(23, -1, -1) %}
        {% set k = 2 ** bit %}
        {% if k < limit %}
    {{ literal('LR7', radix * k) }}
    BLT.S LR4 LR7 {{ tag }}_{{ bit }} ;;
    SUB LR4 LR4 LR7 ;;
            {% set rows = (k // 64 * row_scale) if grouped else k * row_scale %}
            {% set lanes = (k % 64 * lane_scale) if grouped else k * lane_scale %}
            {% if rows %}
    {{ literal('LR7', rows) }}
    ADD LR5 LR5 LR7 ;;
            {% endif %}
            {% if lanes %}
    {{ literal('LR7', lanes) }}
    ADD LR6 LR6 LR7 ;;
            {% endif %}
{{ tag }}_{{ bit }}:
        {% endif %}
    {% endfor %}
{% endmacro %}

{% macro start_cursor() %}
    SET LR4 LR11 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    {{ split('start_batch', h * w, b, 0, 1) }}
    {{ split('start_height', w, h, 0, b) }}
    {# LR4 is stored w; Horner multiplication by the plane's row stride. #}
    SET LR7 CR0 ;;
    {% for bit in range(23, -1, -1) %}
        {% set k = 2 ** bit %}
        {% if k < plane_rows %}
    ADD LR7 LR7 LR7 ;;
        {% endif %}
        {% if plane_rows // k % 2 %}
    ADD LR7 LR7 LR4 ;;
        {% endif %}
    {% endfor %}
    SET LR5 LR7 ;;
{% endmacro %}

{% macro add_const(reg, n) %}
    {% if 0 < n < 256 %}
    INC {{ reg }} {{ n }} ;;
    {% elif n %}
    {{ literal('LR7', n) }}
    ADD {{ reg }} {{ reg }} LR7 ;;
    {% endif %}
{% endmacro %}

# LR5 is the stored column's row base; LR6 is stored h*b + stored b.
# Advance the mixed-radix cursor instead of decoding a flat address per lane.
{% macro row(tag, count, mask) %}
    {% set single = b * h <= 128 and h <= 64 %}
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR8 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; SET LR9 {{ count }} ;;
{{ tag }}_value:
    {% if single %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR9 1 ;;
    {% else %}
    SET LR4 LR6 ; SET LR10 LR5 ;;
    {% if b % 2 and h > 64 %}
    {{ literal('LR7', 64 * b) }}
{{ tag }}_group:
    BLT.S LR4 LR7 {{ tag }}_lane ;;
    SUB LR4 LR4 LR7 ; INC LR10 {{ group }} ; B {{ tag }}_group ;;
    {% endif %}
    {% if b % 2 == 0 and b * h <= 1024 %}
    {# A bounded gather needs no backward branches to select its source row. #}
    {% for step in range((b * h - 1) // 128) %}
    BLT.S LR4 LR2 {{ tag }}_load ;;
    DEC LR4 128 ; INC LR10 1 ;;
    {% endfor %}
    {% else %}
{{ tag }}_lane:
    BLT.S LR4 LR2 {{ tag }}_load ;;
    DEC LR4 128 ; INC LR10 1 ; B {{ tag }}_lane ;;
    {% endif %}
{{ tag }}_load:
    LD.MULT R0 LR10 {{ cr.in0 }} ; DEC LR9 1 ;;
    {% endif %}
    MULT.EE {{ 'LR6' if single else 'LR4' }} CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.one_lane }}.L ;;
    {{ add_const('LR5', dw_rows) }}
    {{ add_const('LR6', dh_words) }}
    {% if dw_rows %}
    BLT.S LR5 {{ cr.width_rows }} {{ tag }}_height ;;
    SUB LR5 LR5 {{ cr.width_rows }} ;;
    {{ add_const('LR6', b) }}
    {% endif %}
{{ tag }}_height:
    BLT.S LR6 {{ cr.height_words }} {{ tag }}_next ;;
    SUB LR6 LR6 {{ cr.height_words }} ;;
    INC LR6 1 ;;
{{ tag }}_next:
    INC LR8 1 ; BNE LR9 CR0 {{ tag }}_value ;;
{{ tag }}_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    INC LR2 128 ;;
batch:
    SET LR11 LR12 ; SET LR14 {{ cr.height }} ;;
height:
    {{ start_cursor() }}
{% if out0_d2 // 128 %}
    SET LR13 {{ cr.full_rows }} ;;
full:
    {{ row('full', 'LR2', 'CR15.L') }}
    DEC LR13 1 ; BNE LR13 CR1 full ;;
{% endif %}
{% if out0_d2 % 128 %}
    {{ row('tail', cr.tail_count, cr.tail ~ '.L') }}
{% endif %}
    INC LR11 {{ out0_d0 }} ; DEC LR14 1 ; BNE LR14 CR1 height ;;
    INC LR12 1 ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
