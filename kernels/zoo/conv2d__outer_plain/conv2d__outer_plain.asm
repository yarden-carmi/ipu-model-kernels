{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set blocks = (cin + 127) // 128 %}
{% set packed = 128 // out0_d2 %}
{% set tail = (out0_d2 - 1) % 8 + 1 %}
{% set split = (out0_d2 - 1) * stride + kh - 1 - padding >= in0_d2 %}
{% macro step(r, n) %}
{% for i in range(0, n | abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255, (n | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}

{% if stride == 1 and kh == 3 and kw == 3 and padding == 1 and in0_d2 == out0_d2 and in0_d3 == out0_d3 and packed > 1 and cin >= 2 and cin <= 128 %}
{# Same-size stencil: the stored input's zero tail covers the bottom tap.
   For the top tap, mask the one lane wrapped from the preceding slot. #}
{% macro fast_tap(x,y) %}
{% set tag = x ~ '_' ~ y %}
{% set slot = ['LR12', 'LR15', 'LR13'][y] %}
{% set mask = ['LR14', 'LR0', 'LR11'][y] %}
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ; {{ ['SUB LR7 LR1 LR14', 'SET LR7 LR1', 'ADD LR7 LR1 LR14'][x] }} ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 {% if x == 0 %}; BEQ LR1 LR0 fast_end_{{ tag }}{% elif x == 2 %}; BGE.S LR7 {{ cr.in0_d3 }} fast_end_{{ tag }}{% endif %} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; SET LR8 LR0 ; SET LR9 LR12 ;;
fast_dot_{{ tag }}:
    MULT.RC.VE {{ slot }} LR8 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 ;;
    MULT.RC.VE {{ slot }} LR9 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; ADD LR7 LR7 {{ cr.in0_d3 }} ; BLT.S LR8 LR10 fast_dot_{{ tag }} ;;
    MULT.RC.VE {{ slot }} LR8 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 ;;
    MULT.RC.VE {{ slot }} LR9 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ;;
fast_end_{{ tag }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
    INC LR15 128 ; INC LR14 1 ; DEC LR4 1 ;;
fast_channel:
    SET LR1 LR0 ; SET LR10 LR0 ; SET LR11 LR0 ;;
    SET LR12 LR15 ; SET LR13 LR15 ; DEC LR11 1 ;;
    DEC LR12 1 ; INC LR13 1 {% if cin > 2 %}; INC LR10 {{ cin - 2 }}{% endif %} ;;
fast_column:
    SET LR5 LR4 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ; INC LR5 1 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% for y in range(3) %}
{% if loop.last %}
    ADD LR7 LR1 {{ cr.in0_d3 }} ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.H {{ qi }} {{ cr.columns }} LR7 ;;
{% endif %}
{% for x in range(3) %}{{ fast_tap(x,y) }}{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.columns }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.in0_d3 }} fast_column ;;
    SET LR4 LR5 ; SET LR1 LR0 ; SET LR12 LR0 ;;
    INC LR12 {{ packed * out0_d2 }} ;;
fast_pack_row:
    SET LR6 LR0 ;;
fast_pack_col:
    LD.MULT.CYCLIC LR1 {{ cr.columns }} LR15 ; SET LR8 {{ cr.src_lo }} ; SET LR9 {{ cr.src_hi }} ;;
    SET LR10 {{ cr.dst_lo }} ; SET LR11 {{ cr.dst_hi }} ;;
    ADDB LRD10 LR6 ;;
    {% for chunk in range((out0_d2 + 7) // 8) %}
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 {{ 8 - tail if loop.first else 0 }} ;;
    {% if not loop.last %}ADDBI LRD8 {{ tail if loop.first else 8 }} ; ADDBI LRD10 {{ tail if loop.first else 8 }} ;;{% endif %}
    {% endfor %}
    ADD LR7 LR1 {{ cr.in0_d3 }} ; LD.MULT.CYCLIC LR7 {{ cr.columns }} LR15 ; SET LR9 LR0 ; SET LR11 LR0 ;;
    SET LR8 LR0 ; SET LR10 LR0 ;;
    ADDBI LRD8 {{ out0_d2 - 1 }} ; ADDB LRD10 LR6 ;;
    ADDBI LRD10 {{ out0_d2 - 1 }} ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 7 ;;
    INC LR1 1 ; INC LR6 {{ out0_d2 }} ;;
    BGE.S LR1 {{ cr.in0_d3 }} fast_pack_tail ;;
    BLT.S LR6 LR12 fast_pack_col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B fast_pack_row ;;
fast_pack_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailds }}.L {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    SET LR7 LR0 ; INC LR2 1 ;;
    {{ step('LR7', out0_d1) }}
    BLT.S LR2 LR7 fast_channel ;;
    HALT ;;
{% else %}
{# Hold both precision components in R0/R1 and stream height vectors. #}
{% macro tap(x, y) %}
{% set tag = x ~ '_' ~ y %}
{% set dy = y - padding %}
    SET LR7 LR6 ; SET LR10 LR15 ; SET LR11 LR0 ;;
    {{ step('LR7', x) }}
    BLT.S LR7 LR0 skip_{{ tag }} ;;
    BGE.S LR7 {{ cr.in0_d3 }} skip_{{ tag }} ;;
    {{ step('LR10', dy) }}
    {{ step('LR11', -dy) }}
    SET LR12 LR0 ;;
    INC LR12 {{ blocks }} ;;
block_{{ tag }}:
    SET LR8 LR0 ; SET LR9 LR15 ; SET LR13 LR15 ;;
{% if cin % 128 %}
    BNE LR12 CR1 full_{{ tag }} ;;
    DEC LR13 {{ 128 - cin % 128 }} ;;
full_{{ tag }}:
{% endif %}
    LD.MULT R0 LR5 {{ cr.weights }} ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; INC LR5 1 ;;
    DEC LR13 1 ;;
    BEQ LR13 LR0 last_{{ tag }} ;;
    DEC LR9 1 ; DEC LR13 1 ;;
dot_{{ tag }}:
    MULT.RC.VE LR10 LR8 0 LR11 {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1 ;;
    MULT.RC.VE LR10 LR9 0 LR11 {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; ADD LR7 LR7 {{ cr.in0_d3 }} ; BLT.S LR8 LR13 dot_{{ tag }} ;;
    ADD LR9 LR8 LR15 ;;
last_{{ tag }}:
    MULT.RC.VE LR10 LR8 0 LR11 {{ full }} {{ qi }} ; ACC.ADD ; ADD LR7 LR7 {{ cr.in0_d3 }} ;;
    MULT.RC.VE LR10 LR9 0 LR11 {{ full }} {{ qi }} ; ACC.ADD ; DEC LR12 1 ;;
    BLT.S LR0 LR12 block_{{ tag }} ;;
    B end_{{ tag }} ;;
skip_{{ tag }}:
    INC LR5 {{ 2 * blocks }} ;;
end_{{ tag }}:
{% endmacro %}

{% macro bias(first) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR5 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
channel:
    SET LR1 LR0 ; SET LR6 LR0 ; SET LR14 LR0 ;;
    {{ step('LR6', -padding) }}
    {{ step('LR14', out0_d3) }}
column:
    SET LR5 LR4 ;;
    {{ bias(true) }}
    {{ bias(false) }}
{% for y in range(kh) %}
{% if split and loop.last %}
    ADD LR7 LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.H {{ qi }} {{ cr.columns }} LR7 ;;
{% endif %}
{% for x in range(kw) %}{{ tap(x, y) }}{% endfor %}
{% endfor %}
{% if packed == 1 and stride == 1 and not split %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR3 ; INC LR6 {{ stride }} ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR1 LR14 column ;;
    SET LR4 LR5 ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ qi }} {{ cr.columns }} LR1 ; INC LR6 {{ stride }} ;;
    INC LR1 1 ;;
    BLT.S LR1 LR14 column ;;

{# Gather the requested height stride and concatenate columns in one row. #}
    SET LR4 LR5 ; SET LR1 LR0 ; SET LR12 LR0 ;;
    {{ step('LR12', packed * out0_d2) }}
pack_row:
    SET LR6 LR0 ;;
pack_col:
    LD.MULT.CYCLIC LR1 {{ cr.columns }} LR15 ; SET LR8 {{ cr.src_lo }} ; SET LR9 {{ cr.src_hi }} ;;
    SET LR10 {{ cr.dst_lo }} ; SET LR11 {{ cr.dst_hi }} ; SET LR7 LR0 ;;
    ADDB LRD10 LR6 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 {{ 8 - tail }} ;;
{% if out0_d2 > 8 %}
    ADDBI LRD8 {{ tail * stride }} ; ADDBI LRD10 {{ tail }} ;;
{% for chunk in range((out0_d2 - tail) // 8) %}
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
{% if not loop.last %}
    ADDBI LRD8 {{ 8 * stride }} ; ADDBI LRD10 8 ;;
{% endif %}
{% endfor %}
{% endif %}
{% if split %}
    ADD LR7 LR1 LR14 ; LD.MULT.CYCLIC LR7 {{ cr.columns }} LR15 ; SET LR9 LR0 ; SET LR11 LR0 ;;
    SET LR8 LR0 ; SET LR10 LR0 ;;
    ADDBI LRD8 {{ (out0_d2 - 1) * stride }} ; ADDB LRD10 LR6 ;;
    ADDBI LRD10 {{ out0_d2 - 1 }} ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 7 ;;
{% endif %}
    INC LR1 1 ; INC LR6 {{ out0_d2 }} ;;
    BGE.S LR1 LR14 pack_tail ;;
    BLT.S LR6 LR12 pack_col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B pack_row ;;
pack_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailds }}.L {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endif %}
    INC LR2 1 ; SET LR14 LR0 ;;
    {{ step('LR14', out0_d1) }}
    BLT.S LR2 LR14 channel ;;
    HALT ;;
{% endif %}
