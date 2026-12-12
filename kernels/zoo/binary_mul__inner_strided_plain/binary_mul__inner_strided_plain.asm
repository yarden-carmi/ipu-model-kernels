{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_full ~ '.L' %}
{% macro product(slot='LR0') -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }}
{%- endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{%- endmacro %}
{% macro lut(table) %}
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    {# Synthesize 1/sqrt(head width) using the seed's LUT sequence. #}
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR4 CR1 ;;
    {% if out0_d3 > 1 %}
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD
    ; INC LR4 1 ; BLT.S LR4 LR7 scale_loop ;;
    {% endif %}
    {{ lut(cr.lut_rsqrt) }}
    ACTIVATE.QUANTIZE rsqrt {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; DEC LR3 1 ;;

{% set heads = out0_d1 %}
{% set width = out0_d3 %}
{% set live = (heads * width + 127) // 128 %}
{% if 2 <= heads <= 32 and width <= 128 and live <= 4 %}
{# Reuse the resident feature rows for the whole token. Split the width
   only at columns where a head crosses a physical row boundary. #}
{% set slots = ['LR0', 'LR1', 'LR2', 'LR7'] %}
{% for slot in slots[1:live] %}
    ADD {{ slot }} {{ slots[loop.index0] }} {{ cr.lane_limit }} ;;
{% endfor %}
token:
    SET LR6 LR5 ;;
{% for slot in slots[:live] %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} {{ slot }} {% if not loop.first %}; INC LR6 1{% endif %} ;;
{% endfor %}
{% set segments = [0] %}
{% for h in range(heads) %}
    {% for r in range(1,live) %}
        {% set x = 128*r - h*width %}
        {% if 0 < x < width and x not in segments %}{% set _ = segments.append(x) %}{% endif %}
    {% endfor %}
{% endfor %}
{% set segments = segments | sort %}
{% for start in segments %}
    {% set end = segments[loop.index] if not loop.last else width %}
    SET LR6 CR0 ; SET LR4 CR0 ;;
    {% if start %}INC LR6 {{ start }} ;;{% endif %}
    DEC LR6 1 ;;
    {% if end > 1 %}INC LR4 {{ end - 1 }} ;;{% endif %}
column_{{ start }}:
    INC LR6 1 ; SET LR13 CR0 ;;
    {% for h in range(heads) %}
        {% set f = h*width + start %}
        {{ product(slots[f // 128]) }} ; ACC.RESHAPE LRD12 LRD14 7
        {% if loop.first %}
            ; ADDB LRD12 LR6 ; SET LR15 CR0 ;;
        {% elif loop.last %}
            ; ADDBI LRD12 {{ f % 128 - ((f-width) % 128) }} ; ADDBI LRD14 1 ; INC LR3 1
            ; {{ store(cr.ds_tail) }} {% if end - start > 1 %}; BLT.S LR6 LR4 column_{{ start }} {% endif %} ;;
        {% else %}
            ; ADDBI LRD12 {{ f % 128 - ((f-width) % 128) }} ; ADDBI LRD14 1 ;;
        {% endif %}
    {% endfor %}
{% endfor %}
    BLT.S LR5 {{ cr.lastrow }} token ; ADD LR5 LR5 {{ cr.tokenstride }} ;;
    HALT ;;
{% else %}
{# Traverse the original token row at head-width intervals. The high
   byte of each pair selects one source and one destination lane. #}
{% macro advance(tag) %}
    ADD LR1 LR1 {{ cr.headstep }} {% if out0_d3 % 128 %}; INC LR2 {{ out0_d3 % 128 }} {% endif %} ;;
    {% if out0_d3 % 128 %}
    BLT.S LR2 {{ cr.lane_limit }} {{ tag }} ;;
    DEC LR2 128 ; INC LR1 1 ;;
    {% endif %}
{{ tag }}:
{% endmacro %}
{% macro gather(tag, n, ds, more=false) %}
    SET LR9 CR0 ; INC LR3 1 ;;
{{ tag }}_head:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    ADDB LRD12 LR2 ; ADDB LRD14 LR9 ;;
    {{ product() }} ; ACC.RESHAPE LRD12 LRD14 7
    {% if n > 1 %}; BLT.S LR9 LR4 {{ tag }}_next {% endif %} ;;
    {{ store(ds) }} ;;
    {% if n > 1 %}B {{ tag }}_end ;;
{{ tag }}_next:
    INC LR9 1 ;;
    {{ advance(tag ~ '_advanced') }}
    B {{ tag }}_head ;;
{{ tag }}_end:
    {% endif %}
    {% if more %}{{ advance(tag ~ '_next_chunk') }}{% endif %}
{% endmacro %}

token:
    SET LR7 LR5 ; SET LR6 CR0 ; SET LR8 CR0 ;;
feature:
    SET LR1 LR7 ; SET LR2 LR6 ;;
    {% if out0_d1 > 128 %}
    SET LR10 CR0 ;;
    INC LR10 {{ ((out0_d1 - 1) // 128 - 1) % 128 + 1 }} ;;
    {% for i in range(((out0_d1 - 1) // 128 - 1) // 128) %}
    INC LR10 128 ;;
    {% endfor %}
    SET LR4 CR0 ;;
    INC LR4 127 ;;
head_chunk:
    {{ gather('full', 128, cr.ds_full, true) }}
    DEC LR10 1 ;;
    BLT.S CR0 LR10 head_chunk ;;
    {% endif %}
    {% set n = (out0_d1 - 1) % 128 + 1 %}
    {% if n > 1 %}
    SET LR4 CR0 ;;
    INC LR4 {{ n - 1 }} ;;
    {% endif %}
    {{ gather('tail', n, cr.ds_tail) }}
    BLT.S LR8 {{ cr.width_last }} next_feature ; INC LR8 1 ; INC LR6 1 ;;
    BLT.S LR5 {{ cr.lastrow }} token ; ADD LR5 LR5 {{ cr.tokenstride }} ;;
    HALT ;;
next_feature:
    BLT.S LR6 {{ cr.lane_limit }} feature ;;
    SET LR6 CR0 ; INC LR7 1 ; B feature ;;
{% endif %}
