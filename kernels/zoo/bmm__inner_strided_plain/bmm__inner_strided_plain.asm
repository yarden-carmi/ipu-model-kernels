{# One key row supplies 128 output columns for a broadcast query feature. #}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro store(half) -%}
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.width }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    DEC LR6 1 ; DEC LR15 1 ;;
batch:
    SET LR3 LR1 ; SET LR4 CR0 ; SET LR2 {{ cr.out0_d1 }} ;;
    DEC LR2 1 ;;
head:
    SET LR7 LR3 ; SET LR8 {{ cr.s0_m }} ;;
    DEC LR8 1 ;;
query:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 CR0 ;;
tile:
    ADD LR10 LR5 LR9 ; SET LR11 LR4 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; INC LR9 1 ; DEC LR11 1 ;;
{% for i in range(32) %}
    {{ mac(i == 0) }} INC LR11 1 ;
    {% if i < 31 %}LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.btiles }} ;
    {% else %}ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.dot }} LR0 ;
    {% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR0 {{ cr.dot }} LR0 ; BEQ LR9 {{ cr.tiles }} last_tile ;;
    {{ store('L') }} B tile ;;
last_tile:
    {{ store('H') }} ADD LR7 LR7 {{ cr.astride }} ; DEC LR8 1 ; BNE LR8 CR0 query ;;
    ADD LR5 LR5 LR13 ; DEC LR2 1 ; BEQ LR2 CR0 next_batch ;;
    SET LR10 CR0 ;;
    INC LR10 32 ;;
    INC.MODP2 LR4 LR10 7 ;;
    BNE LR4 CR0 head ;;
    INC LR3 1 ; B head ;;
next_batch:
    DEC LR15 1 ; BEQ LR15 CR0 done ;;
    ADD LR1 LR1 LR12 ; ADD LR5 LR5 LR14 ; B batch ;;
done:
    HALT ;;
