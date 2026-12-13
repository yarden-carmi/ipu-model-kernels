{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for shift in [28,21,14,7,0] %}
    {% if value >= 2 ** (shift+7) %}
    {% for bit in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) % 128 %} INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;; {% endif %}
    {% endfor %}
{% endmacro %}
{% macro dot(half, first, slot='LR14') -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.dot }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR6 {{ cr.dot }}.{{ half }}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR6 CR0 ;;
{% endmacro %}

{# The heads view walks the original contiguous stream, not one head slice
   per stored row. The layout avoids padding holes in that stream. Read a K
   window directly, fetching a second cyclic slot only on a row split. #}
{% macro load_a(ptr, half, tag) %}
    LD.MULT.CYCLIC {{ ptr }} {{ cr.in0 }} LR0 ;
    {% if k > 128 or 128 % k %}
    BLE.S LR14 {{ 'CR0' if half == 'L' else cr.limits ~ '.L' }} {{ tag }}_ready ;;
    LD.MULT.CYCLIC {{ ptr }} {{ cr.a_next }} LR15 ;;
{{ tag }}_ready:
    {% else %} ;;
    {% endif %}
{% endmacro %}

{% macro packed(tag, count, half) %}
    {% if k <= 128 and 128 % k == 0 and 4*k % 128 == 0 and m*k % 128 == 0 and count*n <= 128 and n <= 32 %}
    {# Stream each key once across all the queries in this packed row. #}
    {% set slots = ['LR0','LR11','LR12','LR10'] %}
    SET LR5 LR2 ;;
    {% for i in range(count) %}
    {% if i > 0 %}
    SET {{ slots[i] }} {{ slots[i-1] }} ;;
    INC {{ slots[i] }} {{ k }} ;;
    {% endif %}
    {% if i*k % 128 == 0 %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} {{ slots[i] }} ;;
    INC LR4 1 ;;
    {% endif %}
    {% endfor %}
    LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR7 CR0 ;;
    {% for j in range(n) %}
    {% for i in range(count) %}
    {{ dot('H',true,slots[i]) }} ;
    {% if i == 0 %} SET LR6 LR7 ; INC LR7 1 {% else %} INC LR6 {{ n }} {% endif %}
    {% if i == count-1 and j < n-1 %}; ADD LR5 LR5 {{ cr.btiles }} ; LD.MULT R0 LR5 {{ cr.in1 }} {% endif %} ;;
    {% endfor %}
    {% endfor %}
    {{ store(cr.store ~ '.' ~ half) }}
    {% else %}
    {{ num('LR10',count) }}
{{ tag }}_query:
    SET LR5 LR2 ;;
    {{ num('LR7', n) }}
    {% if k <= 128 %}
    {{ load_a('LR4','H',tag) }}
    {% endif %}
    {% if k <= 128 and 128 % n == 0 %}
    DEC LR6 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    {% if n > 1 %}
    DEC LR7 1 ;;
{{ tag }}_stream:
    {{ dot('H',true) }} ; INC LR6 1 ; ADD LR5 LR5 {{ cr.btiles }} ; DEC LR7 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ; BNE LR7 CR1 {{ tag }}_stream ;;
    {% endif %}
    {{ dot('H',true) }} ; INC LR6 1 ;;
    INC LR6 1 ;;
    BLT.S LR6 LR15 {{ tag }}_open ;;
    {{ store(cr.dot ~ '.L') }}
{{ tag }}_open:
    {% else %}
{{ tag }}_column:
    {% if k <= 128 %}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    {{ dot('H',true) }} ;;
    {% else %}
    {{ num('LR11',(k-1)//128) }}
    ADD LR12 LR5 LR11 ; ADD LR11 LR4 LR11 ;;
    {{ load_a('LR11','H',tag ~ '_last') }}
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    {{ dot('H',true) }} ;;
{{ tag }}_previous:
    DEC LR11 1 ; DEC LR12 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
    {{ load_a('LR11','L',tag ~ '_full') }}
    {{ dot('L',false) }} ; BLT.S LR4 LR11 {{ tag }}_previous ;;
    {% endif %}
    INC LR6 1 ; ADD LR5 LR5 {{ cr.btiles }} ;;
    BLT.S LR6 LR15 {{ tag }}_open ;;
    {{ store(cr.dot ~ '.L') }}
{{ tag }}_open:
    DEC LR7 1 ; BNE LR7 CR1 {{ tag }}_column ;;
    {% endif %}
    {% if k//128 %}
    {{ num('LR11',k//128) }}
    ADD LR4 LR4 LR11 ;;
    {% endif %}
    {% if k%128 %}
    INC LR14 {{ k%128 }} ;;
    BLT.S LR14 LR15 {{ tag }}_advanced ;;
    DEC LR14 128 ; INC LR4 1 ;;
{{ tag }}_advanced:
    {% endif %}
    DEC LR10 1 ; BNE LR10 CR1 {{ tag }}_query ;;
    {% if count*n % 128 %}
    {{ store(cr.store ~ '.' ~ half) }}
    {% endif %}
    {% set padrows = (4*n+127)//128 - (count*n+127)//128 %}
    {% if padrows %}
    {{ num('LR10',padrows) }}
{{ tag }}_pad:
    {{ store(cr.limits ~ '.H') }}
    DEC LR10 1 ; BNE LR10 CR1 {{ tag }}_pad ;;
    {% endif %}
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ;;
    {{ num('LR13',out0_d0) }}
    {{ num('LR15',128) }}
group:
    {{ num('LR9',out0_d1) }}
    SET LR14 CR0 ;;
head:
    SET LR4 LR1 ;;
    {% if m//4 %}
    {{ num('LR8',m//4) }}
pack:
    {{ packed('full',4,'L') }}
    DEC LR8 1 ; BNE LR8 CR1 pack ;;
    {% endif %}
    {% if m%4 %}
    {{ packed('tail',m%4,'H') }}
    {% endif %}
    SET LR1 LR4 ; ADD LR2 LR2 {{ cr.b_head }} ; DEC LR9 1 ; BNE LR9 CR1 head ;;
    ADD LR1 LR1 {{ cr.a_group }} ; DEC LR13 1 ; BNE LR13 CR1 group ;;
    HALT ;;
