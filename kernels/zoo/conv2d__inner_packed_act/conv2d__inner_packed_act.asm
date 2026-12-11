{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.widths ~ '.L' %}
{% set srcwidth = cr.widths ~ '.H' %}
{% set ow = out0_d3 %}
{% set oh = out0_d2 %}
{% set ip = 128 // in0_d3 %}
{% set spacing = stride if ip == 1 else 1 %}
{% set single_window = stride == 1 and in0_d3 <= 32 %}

{# Make one spatial result row in the accumulator. The left tap uses
   the cyclic slot's preceding lane, masked off at the image boundary. #}
{% macro taps(tag, top) %}
    {% if stride == 1 %}
    SET LR5 LR13 ; ADD LR14 LR3 {{ cr.interior_end }}.H ; SET LR11 {{ cr.bounds }}.H ;;
    ADD LR11 LR11 LR13 ;;
    ADD LR11 LR11 LR13 ;;
    DEC LR11 5 ;;
    DEC LR5 2 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR13 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {% for y in range(3) %}
    {% if y == 0 %}
    BEQ LR2 LR3 {{ tag }}_skip{{ y }} ;;
    SUB LR5 LR2 CR1 ;;
    {% elif y == 1 %}
    SET LR5 LR2 ;;
    {% else %}
    ADD LR5 LR2 CR1 ;;
    BEQ LR5 LR14 {{ tag }}_skip{{ y }} ;;
    {% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ; SET LR9 LR8 ; SET LR6 LR8 ; SET LR7 CR0 ;;
    DEC LR9 1 ; INC LR6 {{ y * 3 + 1 }} ; INC LR7 {{ y * 3 + 1 }} ;;
    {% for x in range(3) %}
    {% if x == 2 %}
    LD.MULT R0 LR11 {{ cr.weights }} ; INC LR11 {{ y * 2 }} ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR13 {{ cr.weights }} ; DEC LR11 {{ y * 2 + 1 }} ;;
    {% else %}
    MULT.RC.VE LR9 LR6 0 {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VE LR9 LR7 0 {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ;;
    {% if not loop.last %}INC LR9 1 ; INC LR6 1 ; INC LR7 1 ;;{% endif %}
    {% endif %}
    {% endfor %}
{{ tag }}_skip{{ y }}:
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ srcwidth }} {{ qo }} {{ cr.spatial }} LR4 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 LR12 {{ tag }}_row ;;
    {% else %}
    {# Slot zero holds the center. Alternate the two odd-row slots so the
       next row's upper tap can reuse this row's lower source. #}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR13 {{ cr.weights }} ; SET LR6 LR15 ; SET LR7 CR0 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR5 LR2 CR1 ; SET LR9 LR8 {% if top %}; BEQ LR2 LR3 {{ tag }}_top{% endif %} ;;
    {% for x in range(3) %}
    MULT.RC.VE LR9 LR6 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 ; {{ 'DEC LR9 1' if x == 0 else 'INC LR9 1' }} {% if x == 2 or (x == 0 and in0_d3 > 100) %}; INC LR7 1{% endif %} {% if x == 2 and top and in0_d3 > 100 %}; B {{ tag }}_center{% endif %} ;;
    {% if x != 1 and not (in0_d3 > 100) %}MULT.RC.VE LR9 LR7 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 {% if x == 2 and top %}; B {{ tag }}_center{% endif %} ;;{% endif %}
    {% endfor %}
    {% if top %}
{{ tag }}_top:
    INC LR6 3 ; INC LR7 3 ;;
    {% endif %}
{{ tag }}_center:
    {% for x in range(3) %}
    {% set idx = ['LR14', 'LR0', 'LR10'][x] %}
    MULT.RC.VE {{ idx }} LR6 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 {% if x == 0 %}; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR11{% if in0_d3 > 100 %} ; INC LR7 1{% endif %}{% elif x == 2 %}; SUB LR9 LR11 CR1 {% if in0_d3 > 100 %}; SUB LR5 LR13 CR1{% else %}; INC LR7 1{% endif %}{% endif %} ;;
    {% if x != 1 and not (in0_d3 > 100) %}MULT.RC.VE {{ idx }} LR7 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 {% if x == 2 %}; SUB LR5 LR13 CR1{% endif %} ;;{% endif %}
    {% endfor %}
    {% for x in range(3) %}
    MULT.RC.VE LR9 LR6 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD
    ; INC LR6 1 {% if x != 0 %}; INC LR9 1{% else %}; SET LR11 LR8 ; SET LR8 LR11{% endif %} {% if x == 2 %}; INC LR7 {{ 2 if in0_d3 > 100 else 1 }}{% elif x == 1 and in0_d3 > 100 %}; DEC LR5 1{% endif %} ;;
    {% if x != 1 and not (x == 0 and in0_d3 > 100) %}MULT.RC.VE LR9 LR7 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1
     {% if x == 0 %}; DEC LR5 1{% elif x == 2 %}; LD.MULT R0 LR5 {{ cr.weights }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ srcwidth }} {{ qo }} {{ cr.spatial }} LR4 ; INC LR2 2 ; INC LR4 1 ; BLT.S LR4 LR12 {{ tag }}_row{% endif %} ;;{% endif %}
    {% endfor %}
    {% endif %}
{% endmacro %}

{# Pack completed spatial rows, crossing the physical row at lane 128.
   Short chunks use the high entries of the reshape descriptor. #}
{% macro pack(count) %}
    SET LR4 CR0 ; SET LR6 {{ cr.src_lo }} ; SET LR7 {{ cr.src_hi }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.spatial }} LR0 ; SET LR14 {{ cr.dst_lo }} ; SET LR15 {{ cr.dst_hi }} ;;
    {% set prev = namespace(src=0, dst=0) %}
    {% for start in range(0, count * ow, 128) %}
    {% set end = [start + 128, count * ow] | min %}
    {% for y in range(start // ow, (end - 1) // ow + 1) %}
    {% set lo = [start, y * ow] | max %}
    {% set hi = [end, (y + 1) * ow] | min %}
    {% if spacing == 2 and lo == y * ow and hi-lo == ow and (lo-start) % 32 == 0 and lo-start <= 64 and 56 <= ow <= 64 and (hi != end or hi-start == 128) %}
    {% set quarter = (lo-start) // 32 %}
    {% if quarter %}SET LR5 CR0 ;; INC LR5 {{ quarter }} ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.STRIDE 64 on off {{ 'LR5' if quarter else 'LR0' }} ; LD.MULT.CYCLIC LR4 {{ cr.spatial }} LR0 ; INC LR4 1 ;;
    {% else %}
    {% set partial_stride = spacing == 2 and lo == y * ow and (lo-start) % 32 == 0 and lo-start <= 96 and hi-lo > 32 %}
    {% if partial_stride %}
    {% set quarter = (lo-start) // 32 %}
    {% if quarter %}SET LR5 CR0 ;; INC LR5 {{ quarter }} ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.STRIDE 64 on on {{ 'LR5' if quarter else 'LR0' }} ;;
    {% endif %}
    {% for at in range(lo + (32 if partial_stride else 0), hi, 8) %}
    {% set n = [hi - at, 8] | min %}
    {% set src = spacing * (at - y * ow - (8 - n)) %}
    {% set dst = at - start - (8 - n) %}
    {# ADDBI saturates. Restore the base after a clipped prefix, or
       before a jump that does not fit in a signed byte. #}
    {% if src != prev.src and (prev.src < 0 or src - prev.src < -128 or src - prev.src > 127) %}
    SET LR6 {{ cr.src_lo }} ; SET LR7 {{ cr.src_hi }} ;;
    {% set prev.src = 0 %}
    {% endif %}
    {% if dst != prev.dst and (prev.dst < 0 or dst - prev.dst < -128 or dst - prev.dst > 127) %}
    SET LR14 {{ cr.dst_lo }} ; SET LR15 {{ cr.dst_hi }} ;;
    {% set prev.dst = 0 %}
    {% endif %}
    {% set reload = at + n == (y + 1) * ow and y + 1 < count %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD6 LRD14 {{ 8 - n }}
    {%- if src != prev.src %} ; ADDBI LRD6 {{ (src - prev.src) % 256 }}{% endif %}
    {%- if dst != prev.dst %} ; ADDBI LRD14 {{ (dst - prev.dst) % 256 }}{% endif %}
    {%- if reload and at + n != end %} ; LD.MULT.CYCLIC LR4 {{ cr.spatial }} LR0 ; INC LR4 1{% endif %}
    {%- if at + n == end %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ full if end-start == 128 else (cr.packds ~ ('.L' if count == 9 else '.H')) }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1{% endif %} ;;
    {% if reload and at + n == end %}LD.MULT.CYCLIC LR4 {{ cr.spatial }} LR0 ; INC LR4 1 ;;{% endif %}
    {% set prev.src = src %}
    {% set prev.dst = dst %}
    {% endfor %}
    {% endif %}
    {% endfor %}
    {% endfor %}
    {% for row in range((count * ow + 127) // 128, (9 * ow + 127) // 128) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.bounds }}.L {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
{% endmacro %}

{# Packed source rows: two horizontal dot tables per phase, one for
   each physical row that can intersect the three-row stencil. #}
{% macro packed_block(tag, count) %}
    {% if single_window %}
    {% for start in range(0, count * ow, 128) %}
    {% set end = [start + 128, count * ow] | min %}
    {% for y in range(start // ow, (end - 1) // ow + 1) %}
    {% set lo = [start, y * ow] | max %}
    {% set hi = [end, (y + 1) * ow] | min %}
    {{ packed_row(tag ~ '_' ~ start ~ '_' ~ y, lo-start, hi-start, lo-y*ow, lo == start, hi == (y+1)*ow) }}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full if end-start == 128 else (cr.packds ~ ('.L' if count == 9 else '.H')) }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {% for row in range((count * ow + 127) // 128, (9 * ow + 127) // 128) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.bounds }}.L {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {% else %}
    SET LR4 CR0 ; SET LR12 CR0 ;;
    DEC LR4 1 {% if count > 1 %}; INC LR12 {{ count - 1 }}{% endif %} ;;
packed_{{ tag }}:
    {{ packed_row(tag, 0, ow, 0, true, true) }}
    BLT.S LR4 LR12 packed_{{ tag }} ;;
    {{ pack(count) }}
    {% endif %}
{% endmacro %}

{% macro packed_row(tag, lo, hi, x, first, advance) %}
    {% if first %}
    LD.MULT R0 LR13 {{ cr.weights }} ; ADD LR11 LR13 CR1 ; SET LR7 LR10 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R1 LR11 {{ cr.weights }} ; SET LR14 CR0 ;;
    INC LR14 128 ; SET LR9 LR8 ;;
    MULT.EE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {% else %}
    SET LR14 CR0 ; SET LR7 LR10 ; SET LR9 LR8 ;;
    INC LR14 128 ;;
    {% endif %}
    {% if single_window %}
    BLT.S LR9 CR0 packed_zero_top_{{ tag }} ; ADD LR11 LR2 LR9 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; B packed_loaded_top_{{ tag }} ;;
packed_zero_top_{{ tag }}:
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
packed_loaded_top_{{ tag }}:
    INC LR9 1 ;;
    BGE.S LR9 LR5 packed_zero_bottom_{{ tag }} ; ADD LR11 LR2 LR9 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR14 ; B packed_loaded_{{ tag }} ;;
packed_zero_bottom_{{ tag }}:
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR14 ;;
packed_loaded_{{ tag }}:
    SET LR9 CR0 ; SET LR6 CR0 ; SET LR15 CR0 ;;
    {% for p in range(1, ip) %}
    INC LR15 1 ;;
    BLT.S LR3 LR15 packed_window_{{ tag }} ;;
    {% set delta = (p * in0_d3 // 16 - (p-1) * in0_d3 // 16) * 16 %}
    {% if delta %}INC LR9 {{ delta }} ;;{% endif %}
    {% endfor %}
packed_window_{{ tag }}:
    {% if x %}INC LR7 {{ 2*x }} ;;{% endif %}
    LD.MULT R0 LR7 {{ cr.weights }} ; SET LR15 CR0 ;;
    {% if not lo %}DEC LR6 1 ;;{% endif %}
    INC LR15 {{ hi - 1 }} {% if lo > 1 %}; INC LR6 {{ lo - 1 }}{% endif %} ;;
packed_pixel_{{ tag }}:
    MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ full }} ; INC LR6 1 ; LD.MULT R1 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    MULT.RC.VV LR9 R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ full }} ; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ; BLT.S LR6 LR15 packed_pixel_{{ tag }} ;;
    {% else %}
    {% for s in range(2) %}
    BLT.S LR9 CR0 skip_{{ tag }}_{{ s }} ; ADD LR11 LR2 LR9 ;;
    BGE.S LR9 LR5 skip_{{ tag }}_{{ s }} ; SET LR6 CR0 ;;
    {% if x %}INC LR7 {{ 2*x }} ;;{% endif %}
    {% if not lo %}DEC LR6 1 ; {% elif lo > 1 %}INC LR6 {{ lo - 1 }} ; {% endif %}LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ; SET LR15 CR0 ;;
    INC LR15 {{ hi - 1 }} ;;
dot_{{ tag }}_{{ s }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ full }} ; INC LR6 1 ; LD.MULT R1 LR7 {{ cr.weights }} ; INC LR7 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ full }} ; LD.MULT R0 LR7 {{ cr.weights }} ; INC LR7 1 ; BLT.S LR6 LR15 dot_{{ tag }}_{{ s }} ;;
    {% if s == 0 and ow > x + hi-lo %}INC LR7 {{ 2 * (ow - x - (hi-lo)) }} ;;{% endif %}
    B after_{{ tag }}_{{ s }} ;;
skip_{{ tag }}_{{ s }}:
    INC LR7 {{ 2 * ow }} ;;
after_{{ tag }}_{{ s }}:
    {% if s == 0 %}INC LR9 1 ;;{% endif %}
    {% endfor %}
    {% endif %}
    {% if advance %}
    {% if not single_window %}ACTIVATE.QUANTIZE {{ act_out0 }} {{ srcwidth }} {{ qo }} {{ cr.spatial }} LR4 ; INC LR4 1 ; {% endif %}INC LR3 {{ stride }} ;;
    ADD LR10 LR10 {{ cr.interior_end }}.L ; SET LR11 CR0 ;;
    {% if stride == 2 %}ADD LR10 LR10 {{ cr.interior_end }}.L ;;{% endif %}
    INC LR11 {{ ip }} ;;
    BLT.S LR3 LR11 phase_{{ tag }} ;;
    DEC LR3 {{ ip }} ; INC LR8 1 ; SUB LR10 LR10 {{ cr.interior_end }}.H ;;
phase_{{ tag }}:
    {% endif %}
{% endmacro %}

{% macro block(tag, count, top=false) %}
    {% if ip > 1 %}
    {{ packed_block(tag, count) }}
    {% else %}
    {% if tag != 'first' %}SET LR4 CR0 ; {% else %}INC LR13 1 ; {% endif %}SET LR12 CR0 {% if stride == 2 %}; {{ 'INC LR15 128' if tag == 'first' and count > 3 else 'SET LR15 CR0' }}{% endif %} ;;
    DEC LR4 1 {% if count == 3 %}; SET LR12 CR1{% elif tag == 'first' and stride == 2 and count > 3 %}; INC LR12 {{ count - 2 }}{% endif %} {% if stride == 2 %}; {% if not (tag == 'first' and count > 3) %}INC LR15 128 ; {% endif %}SUB LR14 LR0 CR1{% endif %} ;;
    {% if count > 3 and not (stride == 2 and tag == 'first') %}INC LR12 {{ count - 2 }} ;;{% elif count == 1 %}DEC LR12 1 ;;{% endif %}
{{ tag }}_row:
    {{ taps(tag, top) }}
    {{ pack(count) }}
    {% endif %}
{% endmacro %}

{% if ip > 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ; SET LR5 CR0 ;;
    INC LR5 {{ (in0_d2 + ip - 1) // ip }} ; DEC LR1 1 ;;
    {% if single_window %}INC LR13 1 ;;{% endif %}
packed_channel:
    SET LR3 CR0 ; SET LR8 CR0 ; ADD LR10 LR13 {{ cr.interior_end }}.H ;;
    INC LR3 {{ ip - 1 }} ; DEC LR8 1 ; SUB LR10 LR10 {{ cr.interior_end }}.L ;;
    INC LR10 2 ;;
    {% if oh >= 9 %}
packed_full:
    {{ block('body', 9) }}
    {# Scratch row counter is not live after packing; use input progress
       to recognize the end of the full output blocks. #}
    SET LR14 CR0 ;;
    INC LR14 {{ (9 * (oh // 9) * stride - 1) // ip }} ;;
    BLT.S LR8 LR14 packed_full ;;
    {% endif %}
    {% if oh % 9 %}{{ block('tail', oh % 9) }}{% endif %}
    ADD LR13 LR13 {{ cr.interior_end }}.H ; ADD LR2 LR2 LR5 ;;
    INC LR13 2 ;;
    BLT.S LR2 {{ cr.bounds }}.H packed_channel ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR13 CR0 ;;
    INC LR8 128 ; SET LR10 CR1 ;;
    {% if stride == 2 %}ADD LR11 LR8 LR8 ;;{% endif %}
    DEC LR1 1 ;;
channel:
    LD.MULT R0 LR13 {{ cr.weights }} ; INC LR13 1 ; SET LR3 LR2 ;;
    LD.MULT R1 LR13 {{ cr.weights }} ; INC LR13 1 ; SET LR4 CR0 {% if stride == 2 and oh >= 4 %}; SET LR15 CR0{% endif %} ;;
    {{ block('first', [oh, 9] | min, true) }}
    {% if oh >= 18 %}
interior:
    {{ block('body', 9) }}
    ADD LR5 LR3 {{ cr.interior_end }}.L ;;
    BLT.S LR2 LR5 interior ;;
    {% endif %}
    {% if oh > 9 and oh % 9 %}{{ block('tail', oh % 9) }}{% endif %}
    BLT.S LR13 {{ cr.bounds }}.H channel ;;
    HALT ;;
{% endif %}
