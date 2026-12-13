{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for shift in [28,21,14,7,0] %}
    {% if value >= 2 ** (shift+7) %}
    {% for bit in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) % 128 %} INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;; {% endif %}
    {% endfor %}
{% endmacro %}

{# Keep the RHS K chunk resident for all queries in this packed row. #}
{% macro chunk(count, half, first) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR1 LR10 ; SET LR15 LR7 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SUB LR15 LR15 {{ cr.heads }} ;;
    {% for slot in range(count) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dot }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR15 {{ cr.dot }}.{{ half }} ; ADD LR15 LR15 {{ cr.heads }} {% if not loop.last %}; ADD LR1 LR1 {{ cr.atiles }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% else %}; INC LR10 1 ; INC LR2 1 {% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro packed(tag, count, storehalf) %}
    SET LR6 LR4 ; SET LR8 LR5 ; SET LR7 CR0 ;;
{{ tag }}_head:
    SET LR10 LR6 ; SET LR2 LR8 ;;
    {% if k > 128 %}
    {{ chunk(count, 'L', true) }}
    {% if (k-1)//128 > 1 %}
    {{ num('LR9', (k-1)//128-1) }}
{{ tag }}_middle:
    {{ chunk(count, 'L', false) }}
    DEC LR9 1 ; BNE LR9 CR1 {{ tag }}_middle ;;
    {% endif %}
    {% endif %}
    {{ chunk(count, 'H', k <= 128) }}
    ADD LR6 LR6 {{ cr.a_head }} ; ADD LR8 LR8 {{ cr.b_head }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.heads }} {{ tag }}_head ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store }}.{{ storehalf }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}

    {% set rhs_offset = (in1_d2-in0_d1*n)*((in1_d1+127)//128) %}
    SET LR0 CR0 ; SET LR3 CR0 ;;
    {{ num('LR5',rhs_offset) }}
    SET LR13 CR0 ;;
    {{ num('LR14',in0_d0) }}
group:
    {{ num('LR12',n) }}
column:
    SET LR4 LR13 ;;
    {% if m//4 %}
    {{ num('LR11',m//4) }}
pack:
    {{ packed('full',4,'L') }}
    {% for i in range(4) %} ADD LR4 LR4 {{ cr.atiles }} ;; {% endfor %}
    DEC LR11 1 ; BNE LR11 CR1 pack ;;
    {% endif %}
    {% if m%4 %}
    {{ packed('tail',m%4,'H') }}
    {% endif %}
    ADD LR5 LR5 {{ cr.btiles }} ; DEC LR12 1 ; BNE LR12 CR1 column ;;
    {{ num('LR1',(in1_d2-n)*((in1_d1+127)//128)) }}
    ADD LR13 LR13 {{ cr.a_group }} ; ADD LR5 LR5 LR1 ; DEC LR14 1 ; BNE LR14 CR1 group ;;
    HALT ;;
