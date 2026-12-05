{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set slots = ['LR10', 'LR11', 'LR12', 'LR13'] %}

{# LR7 walks the input rows; prefetch each new scanline while computing
   from the previous one. LR8 selects the three windows around a slot. #}
{% macro load(slot, advance=true) %}
    {% if advance %}INC LR7 1 ; {% endif %}LD.MULT.CYCLIC LR7 {{ cr.in0 }} {{ slots[slot] }}
{% endmacro %}

{% macro taps(ky, slot, next=-1, prefetch=true) %}
    {% for x in range(3) %}
    {% set window = 'LR9' if x == 1 else 'LR8' %}
    {% set mult = 'MULT.RC.VV ' ~ window ~ ' R0' if x == 2 and stride == 1 else 'MULT.RC.VE ' ~ window ~ ' LR0' %}
    {{ mult }} 0 {{ ['LR14', 'LR0', 'LR15'][x] }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    {{ mult }} 0 {{ ['LR14', 'LR0', 'LR15'][x] }} {{ full }} {{ qi }} ; ACC.ADD
    {%- if x < 2 %} ; ADD {{ 'LR8' if x == 1 else 'LR9' }} {{ window }} CR1 ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.weights }}
    {%- elif next >= 0 and prefetch %} ; INC LR6 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} {{ slots[next] }}
    {%- elif ky < 2 %} ; INC LR6 1
    {%- endif %} ;;
    {% endfor %}
    {% if next >= 0 %}SUB LR8 {{ slots[next] }} CR1 ; LD.MULT R0 LR6 {{ cr.weights }} ;;{% endif %}
{% endmacro %}

{% macro bias(firstslot) %}
    SET LR6 LR3 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR6 1 ; SUB LR8 {{ slots[firstslot] }} CR1 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR6 1 ;;
{% endmacro %}

{% macro first(top) %}
    {{ 'SET LR7 LR1' if top else 'SUB LR7 LR1 CR1' }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} {{ slots[1 if top else 0] }} ;;
    {{ bias(1 if top else 0) }}
    {% if top %}
    INC LR6 6 ; INC LR7 1 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    {% else %}
    INC LR7 1 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    {{ taps(0, 0, 1) }}
    INC LR7 1 ;;
    {% endif %}
    {{ taps(1, 1, 2) }}
    {{ taps(2, 2) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR11 128 ; INC LR12 255 ; INC LR13 255 ;;
    INC LR12 1 ; INC LR13 129 ; SET LR14 CR1 ;;
    SUB LR15 LR0 CR1 ;;
channel:
    SET LR4 CR0 ;;
pair:
    BEQ LR4 CR0 top ;;
    {{ first(false) }}
    B second ;;
top:
    {{ first(true) }}
second:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.H {{ qi }} {{ cr.temp }} LR0 ; INC LR7 1 ;;
    {{ bias(2 if stride == 2 else 1) }}
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    {% if stride == 2 %}
    {{ taps(0, 2, 0) }}
    INC LR7 1 ;;
    {{ taps(1, 0, 1) }}
    {{ taps(2, 1) }}
    {% else %}
    {{ taps(0, 1, 2, false) }}
    {{ taps(1, 2) }}
    BEQ LR4 {{ cr.pairlast }} pack ;;
    {{ load(3, false) }} ; SUB LR8 LR13 CR1 ;;
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    {{ taps(2, 3) }}
pack:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.H {{ qi }} {{ cr.temp }} LR14 ;;
    LD.MULT.CYCLIC LR0 {{ cr.temp }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; {{ 'ACC.STRIDE 64 on off LR0' if stride == 2 else 'ACC.ADD.FIRST' }} ; LD.MULT.CYCLIC LR14 {{ cr.temp }} LR10 ;;
    SET LR6 {{ cr.src0 }} ; SET LR7 {{ cr.src1 }} ; SET LR8 {{ cr.dst0 }} ;;
    SET LR9 {{ cr.dst1 }} ;;
    {% for i in range((out0_d3 + 7) // 8) %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 0 ;;
    {% if not loop.last %}
    {% set step = out0_d3 % 8 if loop.revindex == 2 and out0_d3 % 8 else 8 %}
    ADDBI LRD6 {{ stride * step }} ; ADDBI LRD8 {{ step }} ;;
    {% endif %}
    {% endfor %}
    {% if stride == 1 %}
    {# An all-zero scratch row decodes as 2^-127. Remove that artifact
       before mixing its lanes into the final ReLU-quantized row. #}
    SET LR6 LR3 ;;
    INC LR6 20 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR1 {{ 2 * stride }} ; INC LR4 1 ; BLT.S LR4 {{ cr.pairlast }} pair ;;
    INC LR3 {{ 21 if stride == 1 else 20 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.lastchannel }} channel ;;
    HALT ;;
