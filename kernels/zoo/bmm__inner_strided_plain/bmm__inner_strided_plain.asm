{% if k <= 128 and n <= 128 and b <= 128 and in0_d0 == 1 and in1_d0 == 1 and in0_d1 == in1_d1 and in0_d2 == 128 and in1_d2 == 128 and in0_d3 <= 128 and in1_d3 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;; INC LR13 128 ;;
vhead:
    SET LR4 CR0 ; SET LR5 LR1 ; SET LR6 LR0 ;;
vrow:
    SET LR7 LR3 ; SET LR8 LR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ; SET LR14 {{ cr.n }} ;;
    DEC LR9 1 ; DEC LR14 2 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR12 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
vcol:
    MULT.RC.VV LR12 R0 0 LR12 {{ cr.dot }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dot }}.H ; INC LR9 1 ; ADD LR7 LR7 {{ cr.brow }} ; ADD LR8 LR8 {{ lr.b }} ; BEQ LR9 LR14 vstore ;;
    BLT.S LR8 LR13 vload ;;
    DEC LR8 128 ; SUB LR7 LR7 {{ cr.tile_step }} ;;
vload:
    LD.MULT R0 LR7 {{ cr.in1 }} ; B vcol ;;
vstore:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.mlast }} vnextrow ;;
    ADD LR1 LR1 {{ cr.ahead }} ; ADD LR3 LR3 {{ cr.bhead }} ; INC LR0 1 ; BLT.S LR0 {{ lr.blast }} vhead ;;
    HALT ;;
vnextrow:
    ADD LR5 LR5 {{ cr.arow }} ; ADD LR6 LR6 {{ lr.b }} ;;
    BLT.S LR6 LR13 vrow ;;
    DEC LR6 128 ; SUB LR5 LR5 {{ cr.tile_step }} ; B vrow ;;
{% else %}
{# The two stored tensors have feature lanes; the RHS view transposes them. #}
{% macro columns(tag, half, first) %}
    SET LR8 CR0 ; SET LR9 LR3 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; DEC LR8 1 ;;
{{ tag }}:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.dot }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR8 {{ cr.dot }}.{{ half }} ; INC LR8 1 ; ADD LR9 LR9 {{ cr.brow }} ; BLT.S LR8 LR10 {{ tag }} ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR14 CR0 ;;
head:
    SET LR5 LR1 ; SET LR11 CR0 ;;
row:
    SET LR12 CR0 ; SET LR13 LR2 ;;
tile:
    SET LR10 {{ cr.n }} ;;
    SUB LR10 LR10 LR12 ;;
    {% if n > 128 %}
    SET LR7 CR0 ;; INC LR7 128 ;;
    BLT.S LR10 LR7 tile_size ; SET LR10 LR7 ;;
tile_size:
    {% endif %}
    DEC LR10 2 ; SET LR6 LR5 ; SET LR3 LR13 ;;
    {% if k > 128 %}
    {{ columns('first_full', 'L', true) }}
    {% for chunk in range(1, (k-1)//128) %}
    INC LR6 1 ; INC LR3 1 ;;
    {{ columns('more_' ~ chunk, 'L', false) }}
    {% endfor %}
    INC LR6 1 ; INC LR3 1 ;;
    {% endif %}
    {{ columns('last', 'H', k <= 128) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    {% if n > 128 %}
    INC LR12 128 ; ADD LR13 LR13 {{ cr.tile_step }} ; BLT.S LR12 {{ cr.n }} tile ;;
    {% endif %}
    ADD LR5 LR5 {{ cr.arow }} ; INC LR11 1 ; BLT.S LR11 {{ cr.mlast }} row ;;
    ADD LR1 LR1 {{ cr.ahead }} ; ADD LR2 LR2 {{ cr.bhead }} ; INC LR0 1 ; BLT.S LR0 {{ lr.blast }} head ;;
    HALT ;;
{% endif %}
