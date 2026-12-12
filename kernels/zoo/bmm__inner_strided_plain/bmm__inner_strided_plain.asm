{# For N divisible by 128, packing two adjacent features changes no row
   addresses: each feature still occupies N/128 consecutive rows. #}
{% macro load_b() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.bstride }}
{%- endmacro %}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro step(first=false, finish=false) -%}
    {{ mac(first) }} ; {{ load_b() }} {% if not first %}; INC LR15 1 {% endif %}{% if finish %}; DEC LR12 64 {% endif %};;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; DEC LR4 1 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR15 LR2 ; SET LR12 {{ cr.s0_k }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR11 LR7 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {% for i in range(32) %}
    {{ step(i == 0, loop.last) }}
    {% endfor %}
reduce:
    {% for i in range(30) %}
    {{ step() }}
    {% endfor %}
    {{ mac() }} ; {{ load_b() }} ; INC LR15 1 ; BEQ LR12 CR0 store ;;
    {{ mac() }} ; {{ load_b() }} ; INC LR15 1 ; DEC LR12 32 ;;
    INC.MODP2 LR15 CR1 7 ;;
    BEQ LR15 CR0 block ;;
    DEC LR15 1 ; B reduce ;;
store:
    {{ mac() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR10 1 ; INC LR15 1 ;;
    BLT.S LR10 {{ cr.tiles }} tile ;;
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.s0_m }} row ;;
    INC LR5 1 ; INC LR6 1 ; SUB LR3 LR9 LR10 ;;
    BEQ LR5 {{ cr.s0_b }} done ;;
    ADD LR2 LR2 {{ cr.s0_k }} ; SET LR12 CR0 ; INC LR3 1 ;;
    ADD LR3 LR3 {{ cr.bstride }} ;;
    INC LR12 128 ;;
normalize:
    BLT.S LR2 LR12 next_head ;;
    SUB LR2 LR2 LR12 ; INC LR1 1 ; B normalize ;;
next_head:
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR13 ; ADD LR3 LR3 LR14 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; B head ;;
block:
    INC LR11 1 ; DEC LR15 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ; B reduce ;;
done:
    HALT ;;
