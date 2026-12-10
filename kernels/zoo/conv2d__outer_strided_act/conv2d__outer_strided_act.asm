{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ic = (in0_d2 + 127) // 128 %}
{% set oc = (out0_d2 + 127) // 128 %}

{# Split coefficients occupy the same lane in R0 and R1. #}
{% macro coeff() %}
    LD.MULT R0 LR7 {{ cr.weights }} ; ADD LR8 LR7 CR1 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    LD.MULT R1 LR8 {{ cr.weights }} ; INC LR13 128 ;;
{% endmacro %}

{% macro tap(y, x, chunk) %}
    {% set dy = y - padding %}
    {% set index = 1 + y * kw + x %}
    {% set edge = (dy < 0 and chunk == 0) or (dy > 0 and chunk + 1 >= ic) %}
    SET LR9 CR0 ; SET LR10 CR0 ; INC LR12 {{ index }} ;;
    INC LR9 {{ 128 + dy }} ; INC LR13 {{ index }} {% if edge and dy %}; {{ 'INC' if dy < 0 else 'DEC' }} LR10 {{ dy | abs }}{% endif %} ;;
    MULT.RC.VE LR9 LR12 0 LR10 {{ full }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VE LR9 LR13 0 LR10 {{ full }} {{ qi }} ; ACC.ADD ;;
    DEC LR12 {{ index }} ; DEC LR13 {{ index }} ;;
{% endmacro %}

{% macro column(x, chunk) %}
    {% set dx = x - padding %}
    SET LR5 LR2 ; SET LR8 LR4 ;;
    {% if dx %}{{ 'INC' if dx > 0 else 'DEC' }} LR5 {{ dx | abs }} ;;
    {% endif %}
    {% if dx < 0 %}BLT.S LR5 CR0 skip_{{ chunk }}_{{ x }} ;;{% endif %}
    {% if dx > kw - 1 - 2 * padding %}BGE.S LR5 {{ cr.input_width }} skip_{{ chunk }}_{{ x }} ;;{% endif %}
    {% if dx %}{{ 'INC' if dx > 0 else 'DEC' }} LR8 {{ dx | abs * ic }} ;;{% endif %}
    {% if chunk < ic %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11 ;;
    {% else %}
    SET LR3 {{ cr.wend }} ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR11 ;;
    {% endif %}
    {% if chunk > 0 and padding > 0 %}
    SUB LR3 LR8 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% endif %}
    {% if chunk + 1 < ic and kh > padding + 1 %}
    ADD LR3 LR8 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR15 ;;
    {% endif %}
    {% for y in range(kh) %}{{ tap(y, x, chunk) }}{% endfor %}
skip_{{ chunk }}_{{ x }}:
{% endmacro %}

{% macro vertical(chunk) %}
    {{ 'ADD LR4 LR2 LR2' if ic == 2 else 'SET LR4 LR2' }} ; SET LR7 LR6 ;;
    {% if chunk %}INC LR4 {{ chunk }} ;;{% endif %}
    {{ coeff() }}
    MULT.EE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
ci_{{ chunk }}:
    {% for x in range(kw) %}{{ column(x, chunk) }}{% endfor %}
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
column:
    {% for chunk in range(oc) %}{{ vertical(chunk) }}{% endfor %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.width }} column ;;
    SET LR6 LR14 ;;
    BLT.S LR6 {{ cr.wend }} channel ;;
    HALT ;;
