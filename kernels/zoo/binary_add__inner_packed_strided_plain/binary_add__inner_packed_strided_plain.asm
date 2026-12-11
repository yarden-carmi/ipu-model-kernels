{% set b = in0_d0 %}
{% set h = in0_d1 %}
{% set w = in0_d2 %}
{% set group = (64 * b + 127) // 128 %}
{% set plane_rows = ((h + 63) // 64) * group %}
{% set stride = out0_d0 * out0_d1 %}
{% set dw_rows = stride % w * plane_rows %}
{% set dh_words = (stride // w % h) * b + stride // (h * w) %}
{% set in1_group = (64 * in1_d0 + 127) // 128 %}
{% set in1_step = ((in1_d1 + 63) // 64) * in1_group %}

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
    SET LR8 CR0 ; SET LR9 {{ count }} ;;
{{ tag }}_value:
    {% if b == 1 %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR9 1 ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one_lane }}.L ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    {% else %}
    {# Decode flat storage index LR6 into the packed row and lane. #}
    SET LR4 LR6 ; SET LR10 CR0 ;;
    {% for bit in range(11, -1, -1) %}
      {% set k = 2 ** bit %}
      {% if k < b %}
    {{ literal('LR7', h * w * k) }}
    BLT.S LR4 LR7 {{ tag }}_batch_{{ bit }} ;;
    SUB LR4 LR4 LR7 ;;
    {{ add_const('LR10', ((h * w + 127) // 128) * k) }}
{{ tag }}_batch_{{ bit }}:
      {% endif %}
    {% endfor %}
    {% for bit in range(16, -1, -1) %}
      {% set k = 2 ** bit %}
      {% if 128 * k < h * w %}
    {{ literal('LR7', 128 * k) }}
    BLT.S LR4 LR7 {{ tag }}_row_{{ bit }} ;;
    SUB LR4 LR4 LR7 ;;
    {{ add_const('LR10', k) }}
{{ tag }}_row_{{ bit }}:
      {% endif %}
    {% endfor %}
    LD.MULT R0 LR10 {{ cr.in0 }} ; DEC LR9 1 ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one_lane }}.L ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    {% endif %}
    {% if b != 1 %}
    {{ literal('LR10', out0_d1) }}
    SUB LR10 LR10 LR14 ;;
{{ tag }}_in1_mod64:
    {{ literal('LR7', 64) }}
    BLT.S LR10 LR7 {{ tag }}_in1_mul ;;
    DEC LR10 64 ; B {{ tag }}_in1_mod64 ;;
{{ tag }}_in1_mul:
    SET LR4 LR10 ; SET LR10 CR0 ;;
    {% for bit in range(12) %}
      {% if (b // (2 ** bit)) % 2 %}
    SET LR7 LR4 ;;
        {% for j in range(bit) %} ADD LR7 LR7 LR7 ;; {% endfor %}
    ADD LR10 LR10 LR7 ;;
      {% endif %}
    {% endfor %}
    ADD LR10 LR10 LR12 ;;
{{ tag }}_in1_mod128:
    BLT.S LR10 LR2 {{ tag }}_in1_ready ;;
    DEC LR10 128 ; B {{ tag }}_in1_mod128 ;;
{{ tag }}_in1_ready:
    {% endif %}
{% if b == 1 and 0 < in1_step < 256 and 0 < stride // 128 < 256 and 0 < stride % 128 < 256 %}
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.one_lane }}.L ; INC LR3 {{ in1_step }} ; INC LR5 {{ stride // 128 }} ; INC LR6 {{ stride % 128 }} ;;
    {% else %}
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.one_lane }}.L ;;
    {{ add_const('LR3', in1_step) }}
    {% if b == 1 %}
    {{ add_const('LR5', stride // 128) }}
    {{ add_const('LR6', stride % 128) }}
    {% endif %}
    {% endif %}
    {% if b == 1 %}
    BLT.S LR6 LR2 {{ tag }}_in0_ready ;;
    DEC LR6 128 ; INC LR5 1 ;;
{{ tag }}_in0_ready:
    {% else %}
    {{ add_const('LR6', stride) }}
    {% endif %}
    INC LR8 1 ; BNE LR9 CR0 {{ tag }}_value ;;
{{ tag }}_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    INC LR2 128 ;;
batch:
    SET LR11 LR12 ; SET LR14 {{ cr.height }} ;;
height:
    SET LR6 LR11 ;;
{% if b == 1 %}
    SET LR5 CR0 ;;
in0_start:
    BLT.S LR6 LR2 in0_start_done ;;
    DEC LR6 128 ; INC LR5 1 ; B in0_start ;;
in0_start_done:
{% endif %}
    {# in1 row = batch * width * ceil(height/128) + height/128. #}
    SET LR3 CR0 ;;
    {{ literal('LR4', out0_d1) }}
    SUB LR4 LR4 LR14 ;;
in1_height_loop:
    {{ literal('LR7', 64) }}
    BLT.S LR4 LR7 in1_start_done ;;
    DEC LR4 64 ;;
    {{ add_const('LR3', in1_group) }}
    B in1_height_loop ;;
in1_start_done:
    SET LR10 LR4 ;;
    {% if b != 1 %}
    SET LR10 CR0 ;;
    {% for bit in range(12) %}
      {% if (b // (2 ** bit)) % 2 %}
    SET LR7 LR4 ;;
        {% for j in range(bit) %} ADD LR7 LR7 LR7 ;; {% endfor %}
    ADD LR10 LR10 LR7 ;;
      {% endif %}
    {% endfor %}
    ADD LR10 LR10 LR12 ;;
    {% endif %}
    {% if 64 * b + 64 > 128 %}
in1_lane_split:
    BLT.S LR10 LR2 in1_lane_ready ;;
    DEC LR10 128 ; INC LR3 1 ; B in1_lane_split ;;
in1_lane_ready:
    {% endif %}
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
