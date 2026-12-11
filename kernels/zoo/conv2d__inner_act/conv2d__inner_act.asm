{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.widths ~ '.L' %}
{% set srcwidth = cr.widths ~ '.H' %}
{% set ow = out0_d3 %}
{% set oh = out0_d2 %}

{# Make one spatial result row in the accumulator. The left tap uses
   the cyclic slot's preceding lane, masked off at the image boundary. #}
{% macro taps(tag, top) %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR6 LR8 ; SET LR7 CR0 ;;
    LD.MULT R0 LR13 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {% if top %}BEQ LR2 LR3 {{ tag }}_center ;;{% endif %}
    SUB LR5 LR2 CR1 ; SET LR9 LR8 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ;;
    {% for x in range(3) %}
    MULT.RC.VE LR9 LR6 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 ; {{ 'DEC LR9 1' if x == 0 else 'INC LR9 1' }} ;;
    MULT.RC.VE LR9 LR7 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
    {% endfor %}
{{ tag }}_center:
    ADD LR6 LR8 {{ cr.bounds }}.L ; ADD LR5 LR2 CR1 ; SET LR7 {{ cr.bounds }}.L ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ;;
    {% for x in range(3) %}
    MULT.RC.VE LR11 LR6 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 ; INC LR11 1 {% if x == 2 %}; SUB LR9 LR8 CR1{% endif %} ;;
    MULT.RC.VE LR11 LR7 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 {% if x == 2 %}; SUB LR5 LR13 CR1{% endif %} ;;
    {% endfor %}
    {% for x in range(3) %}
    MULT.RC.VE LR9 LR6 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD
    {%- if x < 2 %} ; INC LR6 1 {% if x == 1 %}; INC LR9 1{% endif %}
    {%- else %} ; INC LR6 1 ; INC LR9 1
     {%- endif %} ;;
    MULT.RC.VE LR9 LR7 {{ 1 if x == 0 else 0 }} {{ 'LR10' if x == 0 else 'LR0' }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 {% if x == 0 %}; DEC LR5 1{% elif x == 2 %}; LD.MULT R0 LR5 {{ cr.weights }}{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ srcwidth }} {{ qo }} {{ cr.spatial }} LR4 ; INC LR2 2 ; INC LR4 1 ; BLT.S LR4 LR12 {{ tag }}_row ;;
{% endmacro %}

{# Pack completed spatial rows, crossing the physical row at lane 128.
   Short chunks use the high entries of the reshape descriptor. #}
{% macro pack(count) %}
    SET LR4 CR0 ;;
    {% for start in range(0, count * ow, 128) %}
    {% set end = [start + 128, count * ow] | min %}
    {% if end - start < 128 %}
    MULT.EE LR10 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    {% endif %}
    {% for y in range(start // ow, (end - 1) // ow + 1) %}
    {% set lo = [start, y * ow] | max %}
    {% set hi = [end, (y + 1) * ow] | min %}
    LD.MULT.CYCLIC LR4 {{ cr.spatial }} LR0 ;;
    SET LR6 {{ cr.src_lo }} ; SET LR7 {{ cr.src_hi }} ; SET LR14 {{ cr.dst_lo }} ;;
    SET LR15 {{ cr.dst_hi }} {% if hi == (y + 1) * ow %}; INC LR4 1{% endif %} ;;
    {% for at in range(lo, hi, 8) %}
    {% set n = [hi - at, 8] | min %}
    {% set src = 2 * (at - y * ow - (8 - n)) %}
    {% set dst = at - start - (8 - n) %}
    {% set prevsrc = 2 * (at - 8 - y * ow) if at > lo else 0 %}
    {% set prevdst = at - 8 - start if at > lo else 0 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.RESHAPE LRD6 LRD14 {{ 8 - n }}
    {%- if src != prevsrc %} ; ADDBI LRD6 {{ (src - prevsrc) % 256 }}{% endif %}
    {%- if dst != prevdst %} ; ADDBI LRD14 {{ (dst - prevdst) % 256 }}{% endif %}
    {%- if at + n == end %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ full if end-start == 128 else (cr.packds ~ ('.L' if count == 9 else '.H')) }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% endfor %}
    {% for row in range((count * ow + 127) // 128, (9 * ow + 127) // 128) %}
    MULT.EE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.interior_end }}.H {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
{% endmacro %}

{% macro block(tag, count, top=false) %}
    SET LR4 CR0 ; SET LR12 CR0 ;;
    DEC LR4 1 {% if count >= 2 %}; SET LR12 {{ 'CR1' if count == 3 else 'CR0' }}{% endif %} ;;
    {% if count > 3 %}INC LR12 {{ count - 2 }} ;;{% elif count == 1 %}DEC LR12 1 ;;{% endif %}
{{ tag }}_row:
    SET LR11 CR0 ;;
    DEC LR11 2 ;;
    {{ taps(tag, top) }}
    {{ pack(count) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR13 CR0 ;;
    INC LR8 128 ; SET LR11 CR0 ; SET LR10 CR1 ;;
    DEC LR11 1 ; DEC LR1 1 ; LD.MASK LR0 {{ cr.weights }} ;;
    ADD LR9 LR8 LR11 ;;
channel:
    LD.MULT R0 LR13 {{ cr.weights }} ; INC LR13 1 ; SET LR3 LR2 ;;
    LD.MULT R1 LR13 {{ cr.weights }} ; INC LR13 1 ;;
    INC LR13 1 ;;
    {{ block('first', [oh, 9] | min, true) }}
    {% if oh >= 18 %}
    ADD LR3 LR3 {{ cr.interior_end }}.L ;;
interior:
    {{ block('body', 9) }}
    BLT.S LR2 LR3 interior ;;
    {% endif %}
    {% if oh > 9 and oh % 9 %}{{ block('tail', oh % 9) }}{% endif %}
    BLT.S LR13 {{ cr.bounds }}.H channel ;;
    HALT ;;
