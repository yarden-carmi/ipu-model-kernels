{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for shift in [28,21,14,7,0] %}
    {% if value >= 2 ** (shift+7) %}
    {% for bit in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) % 128 %} INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;; {% endif %}
    {% endfor %}
{% endmacro %}
{% macro dot(half, first) -%}
    MULT.RC.VV LR14 R0 0 LR0 {{ cr.dot }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR6 {{ cr.dot }}.{{ half }}
{%- endmacro %}
{% macro load_b(ptr) %}
    LD.MULT.CYCLIC {{ ptr }} {{ cr.in1 }} LR0 ;;
    INC {{ ptr }} 1 ; LD.MULT.CYCLIC {{ ptr }} {{ cr.in1 }} LR15 ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR6 CR0 ;;
    INC LR3 1 ;;
{% endmacro %}
{% macro close_pack(slots, half, tag) %}
    {% if slots*n % 128 %}
    {{ store(cr.store ~ '.' ~ half) }}
    {% endif %}
    {% set padrows = (9*n+127)//128 - (slots*n+127)//128 %}
    {% if padrows %}
    {{ num('LR13',padrows) }}
{{ tag }}_pad:
    {{ store(cr.rhsstep ~ '.H') }}
    DEC LR13 1 ; BNE LR13 CR1 {{ tag }}_pad ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR2 {{ cr.initial }}.L ;;
    {{ num('LR10',in0_d0) }}
    {{ num('LR15',128) }}
group:
    {{ num('LR9',in0_d1) }}
    SET LR14 {{ cr.initial }}.H ;;
head:
    SET LR4 LR1 ; SET LR6 CR0 ;;
    {{ num('LR8',m) }}
pack:
    {{ num('LR11',9) }}
query:
    SET LR5 LR2 ;;
    {% if k <= 128 and 128 % n == 0 and n > 1 %}
    {{ num('LR7',n-1) }}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR13 LR5 ; DEC LR6 1 ;;
    LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR0 ;;
fast_column:
    INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR15 ; ADD LR5 LR5 {{ cr.rhsstep }}.L ;;
    {{ dot('H',true) }} ; INC LR6 1 ; SET LR13 LR5 ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ; DEC LR7 1 ; BNE LR7 CR1 fast_column ;;
    INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR15 ;;
    {{ dot('H',true) }} ; INC LR6 1 ;;
    INC LR6 1 ;;
    BLT.S LR6 LR15 row_open ;;
    {{ store(cr.dot ~ '.L') }}
row_open:
    {% else %}
    {{ num('LR7',n) }}
    {% if k <= 128 %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {% endif %}
column:
    SET LR13 LR5 ; SET LR12 LR4 ;;
    {% if k <= 128 %}
    {{ load_b('LR13') }}
    {{ dot('H',true) }} ;;
    {% else %}
    {{ num('LR12',(k-1)//128) }}
    ADD LR13 LR5 LR12 ; ADD LR12 LR4 LR12 ;;
    {{ load_b('LR13') }}
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    {{ dot('H',true) }} ;;
previous_chunk:
    DEC LR12 1 ; DEC LR13 2 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    {{ load_b('LR13') }}
    {{ dot('L',false) }} ; BLT.S LR4 LR12 previous_chunk ;;
    {% endif %}
    INC LR6 1 ; ADD LR5 LR5 {{ cr.rhsstep }}.L ;;
    BLT.S LR6 LR15 row_open ;;
    {{ store(cr.dot ~ '.L') }}
row_open:
    DEC LR7 1 ; BNE LR7 CR1 column ;;
    {% endif %}
    ADD LR4 LR4 {{ cr.a_query }} ; DEC LR11 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 head_done ;;
    BNE LR11 CR0 query ;;
    {{ close_pack(9,'L','full') }}
    B pack ;;
head_done:
    {{ close_pack((m-1)%9+1,'H','tail') }}
    ADD LR1 LR1 {{ cr.atiles }} ; DEC LR9 1 ; BEQ LR9 CR1 group_done ;;
    {{ num('LR13',k) }}
    ADD LR14 LR14 LR13 ;;
head_carry:
    BLT.S LR14 LR15 head ;;
    SUB LR14 LR14 LR15 ; INC LR2 1 ; B head_carry ;;
group_done:
    {{ num('LR13',((in1_d2-2*in0_d1*k)%128+(in0_d1-1)*k)//128) }}
    SUB LR2 LR2 LR13 ;;
    ADD LR1 LR1 {{ cr.a_gap }} ; ADD LR2 LR2 {{ cr.b_group }} ; DEC LR10 1 ; BNE LR10 CR1 group ;;
    HALT ;;
