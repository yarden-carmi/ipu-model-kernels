{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ;
{%- endmacro %}
{% macro group(first=false, final=false, repeat=false) %}
    {{ mac(first) }} SET LR10 LR2 ;
    {% if not final %} ADD LR9 LR9 {{ cr.b_stride }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; {% endif %}
    {% if final %} INC LR14 1 ; {% endif %}
    {% if repeat %} B k_loop ; {% endif %} ;;
{% endmacro %}
{% macro store(half) %}
    LD.MULT R1 LR4 {{ cr.operand }} ;;
    MULT.VE LR11 CR1 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_operand }}.L ; ACC.ADD ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR10 CR0 ;;
head:
    SET LR13 {{ cr.s0_m }} ;;
row:
    SET LR14 CR0 ;;
tile:
    SET LR8 LR1 ; ADD LR9 LR3 LR14 ; SET LR11 {{ cr.last_group }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    {{ group(true) }}
k_loop:
    ADD LR8 LR8 {{ cr.a_stride }} ; LD.MULT R0 LR8 {{ cr.in0 }} ; DEC LR11 1 ; BEQ LR11 CR1 last ;;
    {{ group(false, false, true) }}
last:
    {{ group(false, true) }}
    BLT.S LR14 {{ cr.last_tile }} full ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    {{ store('H') }}
    INC LR4 1 ; ADD LR1 LR8 {{ cr.a_stride }} ; INC LR6 1 ; BLT.S LR6 LR12 row_ready ;;
    SET LR6 CR0 ; SUB LR1 LR1 {{ cr.a_plane }} ;;
    BEQ LR7 LR15 next_plane ;;
    INC LR7 1 ; INC.MODP2 LR2 CR1 7 ;;
    BNE LR2 CR0 row_ready ;;
    INC LR1 1 ; B row_ready ;;
next_plane:
    SET LR7 CR0 ; SET LR2 CR0 ; ADD LR1 LR1 {{ cr.a_plane }} ;;
row_ready:
    DEC LR13 1 ; BNE LR13 CR1 row ;;
    DEC LR5 1 ; BEQ LR5 CR1 done ;;
    SET LR3 LR9 ;;
    INC LR3 1 ; B head ;;
full:
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    {{ store('L') }}
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
