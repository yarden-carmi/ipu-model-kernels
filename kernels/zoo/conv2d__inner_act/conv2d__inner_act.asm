{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.widths ~ '.L' %}
{% set srcwidth = cr.widths ~ '.H' %}
{% set ow = out0_d3 %}
{% set oh = out0_d2 %}

{# Make one spatial result row in the accumulator. The left tap uses
   the cyclic slot's preceding lane, masked off at the image boundary. #}
{% macro taps(tag, top) %}
    {% if stride == 1 %}
    SET LR5 LR13 ; SET LR7 CR0 ; SET LR6 LR8 ;;
    DEC LR5 2 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR13 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ADD LR14 LR3 {{ cr.interior_end }}.H ;;
    {% for y in range(3) %}
    {% if y == 0 %}
    SUB LR5 LR2 CR1 ; DEC LR14 1 ; BEQ LR2 LR3 {{ tag }}_skip{{ y }} ;;
    {% elif y == 1 %}
    SET LR5 LR2 ; SET LR7 CR0 ; SET LR6 LR8 ;;
    {% else %}
    ADD LR5 LR2 CR1 ; BEQ LR2 LR14 {{ tag }}_skip{{ y }} ;;
    {% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 {% if y == 1 %}; INC LR6 3 ; INC LR7 3{% endif %} ;;
    {% for x in range(3) %}
    {% if x == 2 %}
    MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.weights }} ; INC LR7 1 ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; DEC LR11 {{ y * 2 + 1 }} ; LD.MULT R0 LR13 {{ cr.weights }} ; INC LR6 1 ;;
    {% else %}
    {% set idx = ['LR9', 'LR8'][x] %}
    MULT.RC.VE {{ idx }} LR6 0 {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 ;;
    MULT.RC.VE {{ idx }} LR7 0 {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 {% if x == 1 %}; LD.MULT R0 LR11 {{ cr.weights }} {% if y > 0 %}; INC LR11 {{ y * 2 }}{% endif %}{% endif %} ;;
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
    MULT.RC.VE LR9 LR6 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 ; {{ 'DEC LR9 1' if x == 0 else 'INC LR9 1' }} ;;
    MULT.RC.VE LR9 LR7 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 {% if x == 2 and top %}; B {{ tag }}_center{% endif %} ;;
    {% endfor %}
    {% if top %}
{{ tag }}_top:
    INC LR6 3 ; INC LR7 3 ;;
    {% endif %}
{{ tag }}_center:
    {% for x in range(3) %}
    {% set idx = ['LR14', 'LR0', 'LR10'][x] %}
    MULT.RC.VE {{ idx }} LR6 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 {% if x == 0 %}; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR11{% elif x == 2 %}; SUB LR9 LR11 CR1{% endif %} ;;
    MULT.RC.VE {{ idx }} LR7 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 {% if x == 2 %}; SUB LR5 LR13 CR1{% endif %} ;;
    {% endfor %}
    {% for x in range(3) %}
    MULT.RC.VE LR9 LR6 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD
    ; INC LR6 1 {% if x != 0 %}; INC LR9 1{% endif %} ;;
    MULT.RC.VE LR9 LR7 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1
     {% if x == 0 %}; DEC LR5 1{% elif x == 1 %}; SET LR11 LR8 ; SET LR8 LR11{% elif x == 2 %}; LD.MULT R0 LR5 {{ cr.weights }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ srcwidth }} {{ qo }} {{ cr.spatial }} LR4 ; INC LR2 2 ; INC LR4 1 ; BLT.S LR4 LR12 {{ tag }}_row{% endif %} ;;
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
    {% for at in range(lo, hi, 8) %}
    {% set n = [hi - at, 8] | min %}
    {% set src = stride * (at - y * ow - (8 - n)) %}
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
    {% endfor %}
    {% endfor %}
    {% for row in range((count * ow + 127) // 128, (9 * ow + 127) // 128) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.bounds }}.L {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
{% endmacro %}

{% macro block(tag, count, top=false) %}
    SET LR4 CR0 ; SET LR12 CR0 {% if stride == 2 %}; SET LR15 CR0{% else %}; ADD LR15 LR8 CR1{% endif %} ;;
    DEC LR4 1 {% if count == 3 %}; SET LR12 CR1{% endif %} {% if stride == 2 %}; INC LR15 128 ; SUB LR14 LR0 CR1{% endif %} ;;
    {% if count > 3 %}INC LR12 {{ count - 2 }} ;;{% elif count == 1 %}DEC LR12 1 ;;{% endif %}
{{ tag }}_row:
    {{ taps(tag, top) }}
    {{ pack(count) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR13 CR0 ;;
    INC LR8 128 ; SET LR10 CR1 ;;
    {% if stride == 1 %}SUB LR9 LR8 CR1 ; SET LR11 {{ cr.bounds }}.H ;;{% endif %}
    {% if stride == 2 %}ADD LR11 LR8 LR8 ;;{% endif %}
    DEC LR1 1 ;;
channel:
    LD.MULT R0 LR13 {{ cr.weights }} ; INC LR13 1 ; SET LR3 LR2 ;;
    LD.MULT R1 LR13 {{ cr.weights }} ; INC LR13 1 ;;
    INC LR13 1 {% if stride == 1 %}; INC LR11 1{% endif %} ;;
    {{ block('first', [oh, 9] | min, true) }}
    {% if oh >= 18 %}
interior:
    {{ block('body', 9) }}
    ADD LR5 LR3 {{ cr.interior_end }}.L ;;
    BLT.S LR2 LR5 interior ;;
    {% endif %}
    {% if oh > 9 and oh % 9 %}{{ block('tail', oh % 9) }}{% endif %}
    {% if stride == 1 %}INC LR11 5 ;;{% endif %}
    BLT.S LR13 {{ cr.bounds }}.H channel ;;
    HALT ;;
