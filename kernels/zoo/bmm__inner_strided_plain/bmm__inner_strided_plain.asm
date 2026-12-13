{# Reduce a query/key product directly into its destination lane. The
   cyclic windows span adjacent physical K rows when the head straddles
   a row boundary. No intermediate tensor is quantized. #}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for shift in [28,21,14,7,0] %}
    {% if value >= 2 ** (shift+7) %}
    {% for bit in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) % 128 %} INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;; {% endif %}
    {% endfor %}
{% endmacro %}
{% macro store() %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
{% macro dot(half, first) -%}
    MULT.RC.VV LR7 R0 0 LR0 {{ cr.ds }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR9 {{ cr.ds }}.{{ half }} ;
{%- endmacro %}
{% set start = in1_d2//3 %}
{% set end = start+in0_d1*k %}
{% set chunks = (k+127)//128 %}
{% set piped = chunks == 1 and end <= ((in1_d2+127)//128-1)*128 and 128 % n == 0 %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; DEC LR3 1 ;;
    {{ num('LR10',128) }}
group:
    {{ num('LR6',start//128) }}
    ADD LR6 LR6 LR5 ;;
    {{ num('LR7',start%128) }}
head:
    SET LR1 LR4 ; SET LR15 {{ cr.m }} ;;
    SET LR9 CR0 ; SET LR8 CR0 ;;
out_row:
    DEC LR9 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    BNE LR8 CR0 column ;;
query:
    SET LR2 LR6 ;;
    {{ num('LR8',n) }}
    {% if piped %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
column:
    ADD LR13 LR2 CR1 ; LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR10 ; BEQ LR8 CR1 last_column ;;
    {{ dot('H',true) }} INC LR9 1 ; DEC LR8 1 ; ADD LR2 LR2 {{ cr.btiles }} ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; B column ;;
last_column:
    {{ dot('H',true) }} INC LR9 1 ; DEC LR8 1 ;;
    {% else %}
column:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR11 LR1 ; SET LR12 LR2 ;;
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ;;
    {% if in1_d2 % 128 == 0 or end <= (in1_d2//128)*128 %}
    {% set always_next = end <= ((in1_d2+127)//128-1)*128 %}
    {% else %}{% set always_next = false %}{% endif %}
    {% macro second(tag, half) %}
    {% if not always_next %}
    ADD LR13 LR7 {{ 'LR10' if half == 'full' else cr.widths ~ '.H' }} ;;
    BGE.S LR10 LR13 {{ tag }}_ready ;;
    {% endif %}
    ADD LR13 LR12 CR1 ; LD.MULT.CYCLIC LR13 {{ cr.in1 }} LR10 ;;
    {% if not always_next %}
{{ tag }}_ready:
    {% endif %}
    {% endmacro %}
    {% if chunks > 1 %}
    {{ second('first','full') }}
    {{ dot('L',true) }} INC LR9 1 ;;
    {{ num('LR14',chunks-1) }}
chunk:
    INC LR11 1 ; INC LR12 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ; BEQ LR14 CR1 last_chunk ;;
    {{ second('middle','full') }}
    {{ dot('L',false) }} DEC LR14 1 ; B chunk ;;
last_chunk:
    {{ second('last','tail') }}
    {{ dot('H',false) }} DEC LR8 1 ; ADD LR2 LR2 {{ cr.btiles }} ;;
    {% else %}
    {{ second('only','tail') }}
    {{ dot('H',true) }} INC LR9 1 ; DEC LR8 1 ; ADD LR2 LR2 {{ cr.btiles }} ;;
    {% endif %}
    BNE LR8 CR0 row_check ;;
    {% endif %}
    ADD LR1 LR1 {{ cr.astep }} ; DEC LR15 1 ; BEQ LR15 CR1 last_row ;;
row_check:
    BLT.S LR9 {{ cr.widths }}.L continue_row ;;
    {{ store() }}
    SET LR9 CR0 ; B out_row ;;
continue_row:
    BNE LR8 CR0 column ;;
    B query ;;
last_row:
    {{ store() }}
    {% set padrows = ((m+63)//64)*((64*n+127)//128) - (m*n+127)//128 %}
    {% if padrows %}
    {{ num('LR14',padrows) }}
    MULT.EE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
padding:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; DEC LR14 1 ; BNE LR14 CR1 padding ;;
    {% endif %}
    {{ num('LR14',(in0_d3+127)//128) }}
    ADD LR4 LR4 LR14 ; ADD LR7 LR7 {{ cr.k }} ;;
head_wrap:
    BLT.S LR7 LR10 head_check ;;
    SUB LR7 LR7 LR10 ; INC LR6 1 ; B head_wrap ;;
head_check:
    {{ num('LR14',end%128) }}
    BNE LR7 LR14 head ;;
    {{ num('LR14',end//128) }}
    ADD LR14 LR14 LR5 ;;
    BNE LR6 LR14 head ;;
    {{ num('LR14',(m-1)*in0_d1*((in0_d3+127)//128)) }}
    ADD LR4 LR4 LR14 ; ADD LR5 LR5 {{ cr.bgroup }} ; BNE LR5 {{ cr.bend }} group ;;
    HALT ;;
