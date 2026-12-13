{% macro num(reg, value) %}
    {% if value >= 128 and value < 256 %}
    SET {{ reg }} {{ cr.lanes }} ;;
    {% if value > 128 %} INC {{ reg }} {{ value-128 }} ;; {% endif %}
    {% else %}
    SET {{ reg }} CR0 ;;
    {% for shift in [28,21,14,7,0] %}
    {% if value >= 2 ** (shift+7) %}
    {% for bit in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) % 128 %} INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;; {% endif %}
    {% endfor %}
    {% endif %}
{% endmacro %}

{# Keep the original RHS-vector / query-scalar reduction. The query
   view's physical row index is row*heads+head, before packing. #}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro load_b() -%}
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; ADD LR2 LR2 {{ cr.btiles }} ;
{%- endmacro %}
{% macro chunk(tag, first) %}
    ADD LR12 LR15 LR7 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BLT.S LR12 {{ cr.lanes }} {{ tag }}_bounded ;;
    SET LR12 {{ cr.lanes }} ;;
{{ tag }}_bounded:
    ADD LR7 LR7 LR15 ;;
    SUB LR7 LR7 LR12 ; DEC LR12 1 ;;
    DEC LR15 1 ; BEQ LR15 LR12 {{ tag }}_single ;;
{% if first %}
    {{ mac(true) }} {{ load_b() }} INC LR15 1 ;;
{% endif %}
    DEC LR12 2 ;;
    BLT.S LR12 LR15 {{ tag }}_last ;;
{{ tag }}_inner:
    {{ mac(false) }} {{ load_b() }} INC LR15 1 ; BLT.S LR15 LR12 {{ tag }}_inner ;;
{{ tag }}_last:
    {{ mac(false) }} INC LR15 1 ; B after_chunk ;;
{{ tag }}_single:
    {{ mac(first) }} INC LR15 1 ; B after_chunk ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    DEC LR3 1 ;;
    {{ num('LR5', (in1_d2//3)*btiles) }}
    {{ num('LR14', out0_d0) }}
group:
    SET LR13 CR0 ;;
head:
    SET LR9 LR13 ; SET LR8 CR0 ;;
row:
    SET LR4 LR10 ; SET LR6 LR9 ;;
plane:
    BLT.S LR6 {{ cr.in0_d2 }} packed ;;
    SUB LR6 LR6 {{ cr.in0_d2 }} ; ADD LR4 LR4 {{ cr.a_headstep }} ; B plane ;;
packed:
    {% if in0_d2 <= 512 and agroup <= 64 %}
    {# Greedy div/mod by nine, bounded by the physical plane size. #}
    {% for bit in range(12, -1, -1) %}
    {% set block = 2 ** bit %}
    {% if 9*block < in0_d2 %}
    {{ num('LR7', 9*block) }}
    BLT.S LR6 LR7 pack_skip_{{ bit }} ;;
    {{ num('LR12', agroup*block) }}
    SUB LR6 LR6 LR7 ; ADD LR4 LR4 LR12 ;;
pack_skip_{{ bit }}:
    {% endif %}
    {% endfor %}
    {% else %}
    {{ num('LR7', 9) }}
    {{ num('LR12', agroup) }}
pack_group:
    BLT.S LR6 LR7 slot ;;
    DEC LR6 9 ; ADD LR4 LR4 LR12 ; B pack_group ;;
slot:
    {% endif %}
    SET LR7 LR6 ; SET LR6 CR0 ;;
    {% for bit in [8, 4, 2, 1] %}
    {{ num('LR12', bit) }}
    BLT.S LR7 LR12 slot_skip_{{ bit }} ;;
    {{ num('LR12', bit*in0_d3) }}
    ADD LR6 LR6 LR12 ; DEC LR7 {{ bit }} ;;
{% if bit != 1 %}slot_skip_{{ bit }}:{% endif %}
    {% endfor %}
slot_skip_1:
    BLT.S LR6 {{ cr.lanes }} row_ready ;;
    SUB LR6 LR6 {{ cr.lanes }} ; INC LR4 1 ; B slot_skip_1 ;;
row_ready:
    SET LR11 LR5 ;;
tile:
    SET LR1 LR4 ; SET LR15 LR6 ; SET LR2 LR11 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; SET LR7 {{ cr.k }} ;;
    {{ chunk('first', true) }}
more_chunk:
    {{ chunk('more', false) }}
after_chunk:
    BEQ LR7 CR0 store ;;
    INC LR1 1 ; SET LR15 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; ADD LR2 LR2 {{ cr.btiles }} ; B more_chunk ;;
store:
{% if n > 128 %}
    {{ num('LR12', (n-1)//128) }}
    ADD LR12 LR12 LR5 ;;
    BEQ LR11 LR12 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR11 1 ; B tile ;;
last_tile:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR8 1 ;;
    {{ num('LR7', out0_d1) }}
    ADD LR9 LR9 LR7 ; BLT.S LR8 {{ cr.m }} row ;;
    {{ num('LR12', k*btiles) }}
    ADD LR5 LR5 LR12 ; INC LR13 1 ;;
    BLT.S LR13 LR7 head ;;
    {{ num('LR12', in0_d1*a_headstep) }}
    ADD LR10 LR10 LR12 ; ADD LR5 LR5 {{ cr.b_groupskip }} ; DEC LR14 1 ;;
    BNE LR14 CR0 group ;;
    HALT ;;
