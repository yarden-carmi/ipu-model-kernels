{% set flat = in1_head_major | default(k > 256) %}
{% set chunks = (k+127)//128 %}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for shift in [28,21,14,7,0] %}
    {% if value >= 2 ** (shift+7) %}
    {% for bit in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) %} INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;; {% endif %}
    {% endfor %}
{% endmacro %}

{# The head-major view walks the stored RHS by n scalar cells per K.
   Gather only that view into K rows; the ordinary heads view is already K-contiguous. #}
{% if flat %}
    {{ num('LR15',in0_d0) }}
    SET LR5 CR0 ; SET LR0 CR0 ; SET LR3 CR0 ;;
    SET LR9 {{ cr.flat_wrap }} ;;
    SUB LR9 LR9 {{ cr.flat_step }} ;;
rhs_group:
    SET LR6 CR0 ; SET LR11 CR0 ;;
    {{ num('LR12',in0_d1) }}
rhs_head:
    {{ num('LR13',n) }}
rhs_column:
    SET LR2 LR5 ; SET LR7 LR6 ; SET LR8 LR11 ;;
    {{ num('LR10',k) }}
rhs_chunk:
    SET LR4 CR0 ; SET LR14 CR0 ;;
    DEC LR4 1 ; INC LR14 127 ;;
rhs_gather:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one_tail }}.L ; INC LR4 1 ; DEC LR10 1 ; ADD LR2 LR2 {{ cr.flat_step }} ; BLT.S LR8 LR9 rhs_check ;;
    SUB LR2 LR2 {{ cr.flat_wrap }} ; SUB LR8 LR0 {{ cr.flat_step }} ; INC.MODP2 LR7 CR1 7 ;;
    BNE LR7 CR0 rhs_check ;;
    INC LR2 1 ;;
rhs_check:
    ADD LR8 LR8 {{ cr.flat_step }} ; BEQ LR10 CR0 rhs_tail ;;
    BNE LR4 LR14 rhs_gather ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR3 ;;
    INC LR3 1 ; B rhs_chunk ;;
rhs_tail:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in1 }}.L {{ cr.packed }} LR3 ;;
    INC LR3 1 ;;
    ADD LR5 LR5 {{ cr.btiles }} ; DEC LR13 1 ; BNE LR13 CR1 rhs_column ;;
    SUB LR5 LR2 {{ cr.flat_step }} ; SET LR6 LR7 ; SET LR11 LR8 ;;
    ADD LR5 LR5 {{ cr.btiles }} ; DEC LR12 1 ; BNE LR12 CR1 rhs_head ;;
    BEQ LR15 CR1 rhs_done ;;
    {{ num('LR8',k//128) }}
    SUB LR5 LR5 LR8 ; ADD LR5 LR5 {{ cr.flat_wrap }} ; DEC LR15 1 ; B rhs_group ;;
rhs_done:
{% endif %}

{% set rhs = cr.packed if flat else cr.in1 %}
{% macro dot(first, half) -%}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR4 {{ cr.ds }}.{{ half }} ;
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if half == 'L' %}{{ cr.ds }}.L{% else %}{{ cr.one_tail }}.H{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ;;
    DEC LR3 1 ; INC LR14 127 ;;
    {{ num('LR15',in0_d0) }}
group:
    {{ num('LR12',in0_d1) }}
head:
    {{ num('LR13',n) }}
pack_group:
    SET LR4 CR0 ; SET LR11 CR0 ;;
    DEC LR4 1 ; INC LR11 4 ;;
column:
    SET LR5 LR1 ;;
    {{ num('LR8',m) }}
position:
    SET LR6 LR5 ; SET LR7 LR2 ; INC LR4 1 ;;
    LD.MULT R0 LR7 {{ rhs }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    {% if chunks == 1 %}
    {{ dot(true,'H') }} ;;
    {% else %}
    {{ dot(true,'L') }} INC LR6 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    {% if 2 < chunks <= 34 %}
    {% for c in range(chunks-2) %}
    LD.MULT R0 LR7 {{ rhs }} ;;
    {{ dot(false,'L') }} INC LR6 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    {% endfor %}
    {% elif chunks > 2 %}
    {{ num('LR9',chunks-2) }}
dot_chunks:
    LD.MULT R0 LR7 {{ rhs }} ;;
    {{ dot(false,'L') }} INC LR6 1 ; INC LR7 1 ; DEC LR9 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BNE LR9 CR1 dot_chunks ;;
    {% endif %}
    LD.MULT R0 LR7 {{ rhs }} ;;
    {{ dot(false,'H') }} ;;
    {% endif %}
    BNE LR4 LR14 position_done ;;
    {{ store('L') }} INC LR3 1 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
position_done:
    ADD LR5 LR5 {{ cr.achunks }} ; DEC LR8 1 ; BNE LR8 CR1 position ;;
    ADD LR2 LR2 {{ cr.btiles }} ; DEC LR13 1 ; DEC LR11 1 ;;
    BEQ LR13 CR0 head_tail ;;
    BNE LR11 CR0 column ;;
    {% if (4*m)%128 %}
    {{ store('H') }} INC LR3 1 ; B pack_group ;;
    {% else %}
    B pack_group ;;
    {% endif %}
head_tail:
    {% if n%4 %}
    BEQ LR11 CR0 head_store ;;
    {# Fill absent channel slots with zero, but never read beyond the view. #}
    {{ num('LR8',m) }}
zero_position:
    MULT.EE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one_tail }}.L ; INC LR4 1 ; DEC LR8 1 ;;
    BNE LR4 LR14 zero_continue ;;
    {{ store('L') }} INC LR3 1 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
zero_continue:
    BNE LR8 CR0 zero_position ;;
    DEC LR11 1 ; B head_tail ;;
head_store:
    {% endif %}
    {% if (4*m)%128 %}
    {{ store('H') }} INC LR3 1 ;;
    {% endif %}
    ADD LR1 LR1 {{ cr.ahead }} ; DEC LR12 1 ; BNE LR12 CR1 head ;;
    {% if not flat %}
    {{ num('LR10',(in1_d2-in0_d1*n)*((in1_d1+127)//128)) }}
    ADD LR2 LR2 LR10 ;;
    {% endif %}
    DEC LR15 1 ; BNE LR15 CR1 group ;;
    HALT ;;
