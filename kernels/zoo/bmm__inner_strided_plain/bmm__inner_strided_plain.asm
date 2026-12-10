{# Each 64-feature block fits in one query row. Stream keys one load ahead. #}
{% macro load_key() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ;
{%- endmacro %}
{% macro block(first) %}
    {{ load_key() }} ;;
    {% for half in range(2) %}
        {% for i in range(32) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first and half == 0 and i == 0 else '' }} ;
    {% if half != 1 or i != 31 %}{{ load_key() }}{% endif %}
    {% if half != 0 or i != 0 %}INC LR11 1 ;{% endif %} ;;
        {% endfor %}
    {% endfor %}
{% endmacro %}
{# Move the exact power-of-two factor onto the query before the dot. #}
{% macro query() %}
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{% endmacro %}
{% macro store(half) %}
    {# Remove scale-zero decode residue using a 2^-68 round trip. #}
    MULT.VE LR10 {{ cr.guard }} 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR10 {{ cr.guard }} 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;
    INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
head:
    SET LR6 LR1 ; SET LR7 CR0 ;;
row:
    SET LR8 CR0 ; SET LR10 LR6 ;;
    {% if s0_k == 64 %}{{ query() }}{% endif %}
tile:
    ADD LR9 LR3 LR8 ; SET LR10 LR6 ; SET LR11 LR2 ;;
    SET LR15 {{ cr.s0_k }} ; SUB LR9 LR9 {{ cr.tiles }} ;;
    {% if s0_k != 64 %}{{ query() }}{% endif %}
    {{ block(true) }}
    {% if s0_k != 64 %}
    DEC LR15 64 ;;
    BEQ LR15 CR0 emit ;;
more_k:
    INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 same_query ;;
    INC LR10 1 ;;
    {{ query() }}
same_query:
    {{ block(false) }}
    DEC LR15 64 ;;
    BNE LR15 CR0 more_k ;;
emit:
    {% endif %}
    SET LR10 CR0 ; INC LR8 1 ;;
    INC LR10 128 ; BLT.S LR8 {{ cr.tiles }} full_tile ;;
    {{ store('H') }}
    ADD LR6 LR6 {{ cr.arows }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.outer }}.L row ;;
    DEC LR12 1 ; INC LR5 1 ; ADD LR2 LR2 {{ cr.s0_k }} ;;
    BEQ LR12 CR0 done ; SUB LR3 LR9 LR8 ;;
    ADD LR3 LR3 {{ cr.tiles }} ;;
    INC LR3 1 ;;
normalize:
    BLT.S LR2 LR10 normalized ;;
    SUB LR2 LR2 LR10 ; INC LR1 1 ; B normalize ;;
normalized:
    BLT.S LR5 {{ cr.outer }}.H head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; B head ;;
full_tile:
    {{ store('L') }}
    B tile ;;
done:
    HALT ;;
