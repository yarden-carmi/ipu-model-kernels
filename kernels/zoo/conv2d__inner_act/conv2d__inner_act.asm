{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ic = (in0_d3 + 127) // 128 %}
{% set oc = (out0_d3 + 127) // 128 %}
{% set narrow = ic == 1 and oc == 1 and padding == 1 and kh == 3 and kw == 3 and out0_d2 == in0_d2 and in0_d2 >= 3 %}

{# Keep the starter's split coefficients, but slide horizontally instead of vertically. #}
{% macro coeff() %}
    LD.MULT R0 LR7 {{ cr.weights }} ; ADD LR8 LR7 CR1 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    LD.MULT R1 LR8 {{ cr.weights }} ; INC LR13 128 ;;
{% endmacro %}

{% macro tap_row(y, chunk) %}
    {% set dy = y - padding %}
    {% set guarded = dy < 0 or out0_d2 + dy > in0_d2 %}
    {% set left = padding > 0 and chunk > 0 and chunk <= ic %}
    {% set right = kw - 1 > padding and chunk + 1 < ic and (chunk + 1) * 128 < out0_d3 + kw - 1 - padding %}
    SET LR5 LR2 ; SET LR8 LR4 ;;
    {% if dy %}
    {{ 'INC' if dy > 0 else 'DEC' }} LR5 {{ dy | abs }} ; {{ 'INC' if dy > 0 else 'DEC' }} LR8 {{ dy | abs * ic }} ;;
    {% endif %}
    {% if dy < 0 %}BLT.S LR5 CR0 skip_{{ chunk }}_{{ y }} ;;{% endif %}
    {% if out0_d2 + dy > in0_d2 %}BGE.S LR5 {{ cr.input_height }} skip_{{ chunk }}_{{ y }} ;;{% endif %}
    {% if chunk < ic %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ;;
    {% else %}
    SET LR3 {{ cr.wend }} ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR11 ;;
    {% endif %}
    {% if left %}
    SUB LR3 LR8 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% endif %}
    {% if right %}
    ADD LR3 LR8 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR15 ;;
    {% endif %}
    SET LR9 LR11 ; SET LR10 CR0 ;;
    DEC LR9 {{ padding }} ; INC LR10 {{ padding if not left else 0 }} ;;
    {% for x in range(kw) %}
    {% set dx = x - padding %}
    {% set shift = -dx if (dx < 0 and not left) or (dx > 0 and not right) else 0 %}
    {% set prev = 1 - dx if (dx - 1 < 0 and not left) or (dx - 1 > 0 and not right) else 0 %}
    MULT.RC.VE LR9 LR12 0 LR10 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1{% if not loop.first %} ; INC LR9 1{% if shift != prev %} ; DEC LR10 1{% endif %}{% endif %} ;;
    MULT.RC.VE LR9 LR13 0 LR10 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ;;
    {% endfor %}
    {% if guarded %}B end_{{ chunk }}_{{ y }} ;;
skip_{{ chunk }}_{{ y }}:
    INC LR12 {{ kw }} ; INC LR13 {{ kw }} ;;
end_{{ chunk }}_{{ y }}:
    {% endif %}
{% endmacro %}

{# Pre-padded tiles need no vertical guards. Load the next center row
   alongside the last product, and its right neighbor before the +1 tap. #}
{% macro pipelined(chunk) %}
    {% set right = chunk + 1 < ic and (chunk + 1) * 128 < out0_d3 + kw - 1 %}
    SET LR5 LR4 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR11 ;;
    {% for y in range(kh) %}
    MULT.RC.VE LR11 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1{% if right %} ; ADD LR3 LR5 CR1{% endif %} ;;
    MULT.RC.VE LR11 LR13 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; SET LR9 LR11 ; SET LR10 CR0{% if right %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR15{% endif %} ;;
    {% for x in range(1, kw) %}
    MULT.RC.VE LR9 LR12 0 LR10 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1 ; INC LR9 1{% if not right %} ; DEC LR10 1{% endif %} ;;
    MULT.RC.VE LR9 LR13 0 LR10 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1{% if loop.last and y + 1 < kh %} ; INC LR5 {{ ic }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR11{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

{# Vertical bounds are constant for each output-row region. Stream the
   valid rows only, overlapping the next row load with the last product. #}
{% macro narrow_row(tag, first, end) %}
    SET LR4 LR2 ; SET LR7 LR6 ;;
    {% if first == 0 %}DEC LR4 1 ;;{% endif %}
    {{ coeff() }}
    MULT.EE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
ci_{{ tag }}:
    SET LR5 LR4 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR11 ; SET LR10 CR1 ;;
    {% for y in range(first, end) %}
    {% if loop.first and first %}INC LR12 {{ first * kw }} ; INC LR13 {{ first * kw }} ;;{% endif %}
    SUB LR9 LR11 CR1 ;;
    {% for x in range(kw) %}
    MULT.RC.VE LR9 LR12 0 LR10 {{ full }} {{ qi }} ; ACC.ADD ; INC LR12 1{% if x %} ; INC LR9 1 ; DEC LR10 1{% endif %} ;;
    MULT.RC.VE LR9 LR13 0 LR10 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1{% if x == kw - 1 and y + 1 < end %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR11 ; SET LR10 CR1{% endif %} ;;
    {% endfor %}
    {% endfor %}
    INC LR7 2 ; ADD LR4 LR4 {{ cr.plane }} ; BGE.S LR7 LR14 store_{{ tag }} ;;
    {{ coeff() }}
    B ci_{{ tag }} ;;
store_{{ tag }}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}

{% macro horizontal(chunk) %}
    {{ 'ADD LR4 LR2 LR2' if ic == 2 else 'SET LR4 LR2' }} ; SET LR7 LR6 ;;
    {% if chunk %}INC LR4 {{ chunk }} ;;{% endif %}
    {{ coeff() }}
    MULT.EE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
ci_{{ chunk }}:
    {% if padding == 0 and out0_d2 + kh - 1 <= in0_d2 and chunk < ic %}
    {{ pipelined(chunk) }}
    {% else %}
    {% for y in range(kh) %}{{ tap_row(y, chunk) }}{% endfor %}
    {% endif %}
    {% if cin > 1 %}
    INC LR7 2 ; ADD LR4 LR4 {{ cr.plane }} ;;
    BGE.S LR7 LR14 store_{{ chunk }} ;;
    {{ coeff() }}
    B ci_{{ chunk }} ;;
store_{{ chunk }}:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail if chunk == oc - 1 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR11 CR0 ; SET LR15 CR0 ;;
    INC LR11 128 ; INC LR15 255 ;;
    INC LR15 1 ;;
channel:
    SET LR2 CR0 ; ADD LR14 LR6 {{ cr.ciend }} ;;
    {% if narrow %}
    {{ narrow_row('top', 1, 3) }}
    SET LR15 {{ cr.height }} ;;
    DEC LR15 1 ;;
row:
    {{ narrow_row('middle', 0, 3) }}
    BLT.S LR2 LR15 row ;;
    {{ narrow_row('bottom', 0, 2) }}
    {% else %}
row:
    {% for chunk in range(oc) %}{{ horizontal(chunk) }}{% endfor %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.height }} row ;;
    {% endif %}
    SET LR6 LR14 ;;
    BLT.S LR6 {{ cr.wend }} channel ;;
    HALT ;;
