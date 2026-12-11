{# One key row supplies 128 output columns for a broadcast query feature. #}
{% macro mac(first, slot='LR0') -%}
    MULT.RC.VE {{ slot }} LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    DEC LR6 1 ; DEC LR15 1 ;;
batch:
    SET LR3 LR1 ; SET LR4 CR0 ; SET LR2 {{ cr.out0_d1 }} ;;
    DEC LR2 1 ;;
head:
    SET LR7 LR3 ; SET LR8 {{ cr.m }} ;;
    DEC LR8 1 ; BEQ {{ cr.tiles }} {{ cr.schedule }}.H paired ;;
query:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 CR0 ;;
tile:
    ADD LR10 LR5 LR9 ; SET LR11 LR4 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; INC LR9 1 ; DEC LR11 1 ;;
{% macro block(first) %}
{% for i in range(31) %}
    {{ mac(first and i == 0) }} INC LR11 1 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.btiles }} ;;
{% endfor %}
{% if first %}
    BNE {{ cr.schedule }}.L CR0 end_reduce ;;
    {{ mac(false) }} INC LR11 1 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.btiles }} ;;
{% endif %}
{% endmacro %}
    {{ block(true) }}
    {{ block(false) }}
end_reduce:
    {{ mac(false) }} INC LR11 1 ; BEQ LR9 {{ cr.tiles }} last_tile ;;
    {{ store('L') }} B tile ;;
last_tile:
    {{ store('H') }} ADD LR7 LR7 {{ cr.astride }} ; DEC LR8 1 ; BNE LR8 CR0 query ;;
head_done:
    ADD LR5 LR5 LR13 ; DEC LR2 1 ; BEQ LR2 CR0 next_batch ;;
    INC.MODP2 LR4 {{ cr.k }} 7 ;;
    BNE LR4 CR0 head ;;
    INC LR3 1 ; B head ;;
next_batch:
    DEC LR15 1 ; BEQ LR15 CR0 done ;;
    ADD LR1 LR1 LR12 ; ADD LR5 LR5 LR14 ; B batch ;;

{# In the two-tile schedule, keep the first RHS row for each tile in
   dedicated slots. The last MAC of tile 1 can then load the next query. #}
paired:
    SET LR9 CR0 ; SET LR10 LR5 ; SET LR11 LR4 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    INC LR9 128 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR9 ;;
    INC LR9 128 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR9 ;;
    DEC LR9 128 ; BEQ {{ cr.schedule }}.L CR0 pair64 ;;

{% macro paired_rows(k) %}
pair{{ k }}:
{% for tile in range(2) %}
    {{ mac(true, 'LR9') }} SET LR11 LR4 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 {{ 'LR5' if tile == 0 else 'LR10' }} {{ cr.btiles }} ;;
{% for i in range(k//2-1) %}
{% for j in range(2) %}
    {{ mac(false) }} INC LR11 1 ; ADD LR10 LR10 {{ cr.btiles }} ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;
{% if tile == 1 and i == k//2-2 %}
    {% if j == 0 %} DEC LR9 128 ; {% else %} DEC LR8 1 ; BEQ LR8 CR0 pair_last{{ k }} ; {% endif %}
{% elif tile == 0 and i == k//2-2 and j == 1 %}
    INC LR9 128 ;
{% endif %} ;;
{% endfor %}
{% endfor %}
{% if tile == 0 %}
    {{ mac(false) }} {{ store('L') }} INC LR11 1 ; ADD LR10 LR5 CR1 ;;
{% else %}
    {{ mac(false) }} {{ store('H') }} INC LR11 1 ; ADD LR7 LR7 {{ cr.astride }} ; LD.MULT R0 LR7 {{ cr.in0 }} ; B pair{{ k }} ;;
{% endif %}
{% endfor %}
pair_last{{ k }}:
    {{ mac(false) }} {{ store('H') }} INC LR11 1 ; B head_done ;;
{% endmacro %}
    {{ paired_rows(32) }}
    {{ paired_rows(64) }}
done:
    HALT ;;
