{# Keep the reduction on K lanes. Stream each key row through both
   resident queries before replacing it; reduce directly into the store row. #}
{% set packed = n <= 64 and m > 1 %}
{% set step = (in1_d3 + 127)//128 %}
{% set fixed_pair = packed and (2*k)%128 == 0 and k < 128 and m%2 == 0 %}
{% macro dot(query, lane, pipe=false, store=false, ds='L', branch='') -%}
    MULT.RC.VV {{ query }} R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ;
    AGG.SUM.FIRST {{ lane }} {{ cr.dotds }}.L ; INC {{ lane }} 1 ;
    {% if pipe %} LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR9 {{ step }} ; {% endif %}
    {% if store %} ACTIVATE.QUANTIZE {{ act_out0|default('identity') }} {{ cr.outds }}.{{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; {% endif %}
    {{ branch }} ;;
{%- endmacro %}
{% macro tile(tag, width, pair, ds) %}
    SET LR12 CR0 ; SET LR9 LR8 ; {% if width > 32 %} SET LR14 CR0 ; {% endif %} LD.MULT R0 LR8 {{ cr.in1 }} ;;
    DEC LR12 1 ; {% if pair %} SET LR13 {{ cr.pairlane }} ; {% endif %} ;;
    {% if width > 32 %}
    INC LR14 {{ width-(2 if pair else 3) }} ;;
{{ tag }}_dots:
    {{ dot('LR10', 'LR12', not pair, branch='' if pair else 'BLT.S LR12 LR14 ' ~ tag ~ '_dots') }}
    {% if pair %} {{ dot('LR11', 'LR13', true, branch='BLT.S LR12 LR14 ' ~ tag ~ '_dots') }} {% endif %}
    {% else %}
    {% for j in range(width-1) %}
    {{ dot('LR10', 'LR12', not pair) }}
    {% if pair %} {{ dot('LR11', 'LR13', true) }} {% endif %}
    {% endfor %}
    {% endif %}
    {{ dot('LR10', 'LR12', store=not pair, ds=ds) }}
    {% if pair %} {{ dot('LR11', 'LR13', store=true, ds=ds) }} {% endif %}
{% endmacro %}
{% macro queries(pair, tag) %}
    SET LR8 LR3 ; {% if not fixed_pair %} SET LR10 LR5 ; {% endif %} LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    {% if pair and not fixed_pair %}
    SET LR11 LR10 ;;
    INC LR11 {{ k }} ;;
    {% endif %}
    {% if n > 128 %}
    ADD LR15 LR3 {{ cr.bouter }} ;;
    {% if n%128 %} DEC LR15 {{ (n%128)*step }} ;; {% endif %}
{{ tag }}_full:
    {{ tile(tag ~ '_full',128,false,'L') }}
    INC LR8 {{ 128*step }} ;;
    BLT.S LR8 LR15 {{ tag }}_full ;;
    {% endif %}
    {% if n <= 128 or n % 128 %}
    {{ tile(tag ~ '_tail',(n-1)%128+1,pair,'L' if pair else 'H') }}
    {% endif %}
{% endmacro %}
{% macro advance(count, tag) %}
    {% set words = count*k//128 %}
    {% set tail = count*k%128 %}
    {% if words %} INC LR6 {{ words }} ;; {% endif %}
    {% if tail %}
    INC LR5 {{ tail }} ; SET LR14 CR1 ;;
    INC LR14 127 ;;
    BLT.S LR5 LR14 {{ tag }}_advanced ;;
    DEC LR5 128 ; INC LR6 1 ;;
{{ tag }}_advanced:
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
    {% if fixed_pair %} SET LR11 {{ cr.k }} ;; {% endif %}
head:
    SET LR7 {{ cr.groups }} ;;
group:
    {% if packed and m % 2 %} BEQ LR7 CR1 single ;; {% endif %}
    {{ queries(packed,'main') }}
    {{ advance(2 if packed else 1, 'main') }}
    DEC LR7 1 ; BNE LR7 CR1 group ;;
    {% if packed and m % 2 %}
    B next_head ;;
single:
    {{ queries(false,'single') }}
    {{ advance(1, 'single') }}
    {% endif %}
next_head:
    ADD LR3 LR3 {{ cr.bouter }} ; BLT.S LR1 {{ cr.outend }} head ;;
    HALT ;;
